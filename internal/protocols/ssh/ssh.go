package sshproto

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neoaccess/internal/sessions"
	"github.com/NeoLabs-Systems/neoaccess/internal/vault"
	"github.com/NeoLabs-Systems/neolabs-go/wsgate"
	"github.com/coder/websocket"
	"github.com/google/uuid"
	"golang.org/x/crypto/ssh"
)

// Gateway bridges authenticated WebSocket connections to SSH PTY sessions.
type Gateway struct {
	gate     *wsgate.Gate
	hosts    *hosts.Service
	vault    *vault.Service
	registry *sessions.Registry
	log      *slog.Logger
}

// NewGateway creates an SSH WebSocket gateway.
func NewGateway(gate *wsgate.Gate, hostsSvc *hosts.Service, vaultSvc *vault.Service, registry *sessions.Registry, log *slog.Logger) *Gateway {
	return &Gateway{
		gate:     gate,
		hosts:    hostsSvc,
		vault:    vaultSvc,
		registry: registry,
		log:      log,
	}
}

// Register mounts the SSH WebSocket endpoint on mux.
func (g *Gateway) Register(mux *http.ServeMux) {
	mux.HandleFunc("GET /ws/ssh/{hostId}", g.handleWS)
}

type controlMessage struct {
	Type string `json:"type"`
	Cols int    `json:"cols,omitempty"`
	Rows int    `json:"rows,omitempty"`
	Data string `json:"data,omitempty"`
}

func (g *Gateway) handleWS(w http.ResponseWriter, r *http.Request) {
	userID, ok := g.gate.Admit(w, r)
	if !ok {
		return
	}

	hostID := r.PathValue("hostId")
	target, err := g.hosts.GetByID(r.Context(), userID, hostID)
	if err != nil {
		http.Error(w, "Host not found", http.StatusNotFound)
		return
	}
	if target.Protocol != hosts.ProtoSSH {
		http.Error(w, "Host does not use SSH protocol", http.StatusBadRequest)
		return
	}

	cols := parseDim(r.URL.Query().Get("cols"), 100)
	rows := parseDim(r.URL.Query().Get("rows"), 32)

	conn, err := g.gate.Accept(w, r)
	if err != nil {
		return
	}
	defer conn.Terminate()

	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	go conn.KeepAlive(ctx, 25*time.Second)

	_ = conn.SendJSON(map[string]any{
		"type":   "status",
		"status": "connecting",
		"detail": fmt.Sprintf("Connecting to %s:%d...", target.Hostname, target.Port),
	})

	authMethods, username, err := g.buildAuth(ctx, userID, target)
	if err != nil {
		_ = conn.SendJSON(map[string]any{"type": "error", "message": err.Error()})
		conn.Close(websocket.StatusNormalClosure, "auth config error")
		return
	}
	if username == "" {
		username = "root"
	}

	var seenFingerprint string
	hostKeyCB := func(hostname string, remote net.Addr, key ssh.PublicKey) error {
		fp := ssh.FingerprintSHA256(key)
		seenFingerprint = fp
		if target.HostKeyFingerprint != "" && target.HostKeyFingerprint != fp {
			return fmt.Errorf("SSH host key changed (expected %s, got %s)", target.HostKeyFingerprint, fp)
		}
		return nil
	}

	clientCfg := &ssh.ClientConfig{
		User:            username,
		Auth:            authMethods,
		HostKeyCallback: hostKeyCB,
		Timeout:         12 * time.Second,
	}

	addr := net.JoinHostPort(target.Hostname, strconv.Itoa(target.Port))
	sshClient, err := ssh.Dial("tcp", addr, clientCfg)
	if err != nil {
		_ = conn.SendJSON(map[string]any{
			"type":    "error",
			"message": fmt.Sprintf("SSH connection failed: %v", err),
		})
		conn.Close(websocket.StatusNormalClosure, "ssh dial failed")
		return
	}
	defer sshClient.Close()

	sshSess, err := sshClient.NewSession()
	if err != nil {
		_ = conn.SendJSON(map[string]any{
			"type":    "error",
			"message": fmt.Sprintf("Failed to open SSH session: %v", err),
		})
		conn.Close(websocket.StatusNormalClosure, "ssh session failed")
		return
	}
	defer sshSess.Close()

	modes := ssh.TerminalModes{
		ssh.ECHO:          1,
		ssh.TTY_OP_ISPEED: 14400,
		ssh.TTY_OP_OSPEED: 14400,
	}
	if err := sshSess.RequestPty("xterm-256color", rows, cols, modes); err != nil {
		_ = conn.SendJSON(map[string]any{
			"type":    "error",
			"message": fmt.Sprintf("Failed to allocate PTY: %v", err),
		})
		conn.Close(websocket.StatusNormalClosure, "pty failed")
		return
	}

	stdin, err := sshSess.StdinPipe()
	if err != nil {
		_ = conn.SendJSON(map[string]any{"type": "error", "message": "Failed to open stdin pipe"})
		return
	}
	stdout, err := sshSess.StdoutPipe()
	if err != nil {
		_ = conn.SendJSON(map[string]any{"type": "error", "message": "Failed to open stdout pipe"})
		return
	}
	stderr, err := sshSess.StderrPipe()
	if err != nil {
		_ = conn.SendJSON(map[string]any{"type": "error", "message": "Failed to open stderr pipe"})
		return
	}

	if err := sshSess.Shell(); err != nil {
		_ = conn.SendJSON(map[string]any{
			"type":    "error",
			"message": fmt.Sprintf("Failed to start shell: %v", err),
		})
		return
	}

	sessionID := uuid.NewString()
	g.hosts.RecordConnected(context.Background(), userID, target.ID, seenFingerprint)
	g.registry.Track(context.Background(), sessions.ActiveSession{
		ID:         sessionID,
		UserID:     userID,
		HostID:     target.ID,
		HostName:   target.Name,
		Protocol:   hosts.ProtoSSH,
		RemoteAddr: conn.RemoteAddr(),
	})
	defer g.registry.Untrack(context.Background(), sessionID)

	_ = conn.SendJSON(map[string]any{
		"type":        "status",
		"status":      "connected",
		"sessionId":   sessionID,
		"fingerprint": seenFingerprint,
	})

	// Stream stdout and stderr to the WebSocket as binary frames.
	pipeOutput := func(src io.Reader) {
		buf := make([]byte, 8192)
		for {
			n, rerr := src.Read(buf)
			if n > 0 {
				chunk := make([]byte, n)
				copy(chunk, buf[:n])
				if err := conn.SendBinary(chunk); err != nil {
					cancel()
					return
				}
			}
			if rerr != nil {
				return
			}
		}
	}

	go pipeOutput(stdout)
	go pipeOutput(stderr)

	// Notify client when remote shell exits.
	doneCh := make(chan error, 1)
	go func() {
		doneCh <- sshSess.Wait()
		cancel()
	}()

	// Read client input (binary = raw terminal bytes, text = JSON control frames).
	for {
		binary, data, err := conn.Read(ctx)
		if err != nil {
			break
		}
		if binary {
			if _, werr := stdin.Write(data); werr != nil {
				break
			}
			continue
		}
		var msg controlMessage
		if json.Unmarshal(data, &msg) != nil {
			continue
		}
		switch msg.Type {
		case "input":
			if msg.Data != "" {
				if _, werr := io.WriteString(stdin, msg.Data); werr != nil {
					cancel()
				}
			}
		case "resize":
			if msg.Cols > 0 && msg.Rows > 0 {
				_ = sshSess.WindowChange(clampDim(msg.Rows), clampDim(msg.Cols))
			}
		case "ping":
			_ = conn.SendJSON(map[string]string{"type": "pong"})
		}
	}

	select {
	case werr := <-doneCh:
		if werr != nil && !errors.Is(werr, io.EOF) {
			g.log.Debug("ssh session exited", "host", target.Hostname, "err", werr)
		}
	default:
	}
	_ = conn.SendJSON(map[string]any{"type": "status", "status": "disconnected"})
	conn.Close(websocket.StatusNormalClosure, "session ended")
}

func (g *Gateway) buildAuth(ctx context.Context, userID int64, target hosts.Host) ([]ssh.AuthMethod, string, error) {
	username := strings.TrimSpace(target.Username)
	if target.CredentialID == nil || *target.CredentialID == "" {
		return nil, username, errors.New("no credential assigned to this host — select a Vault credential first")
	}

	cred, err := g.vault.Resolve(ctx, userID, *target.CredentialID)
	if err != nil {
		return nil, username, errors.New("assigned Vault credential could not be loaded")
	}
	if username == "" {
		username = strings.TrimSpace(cred.Username)
	}

	var methods []ssh.AuthMethod
	switch cred.Kind {
	case vault.KindPassword:
		if cred.Secret == "" {
			return nil, username, errors.New("Vault password credential is empty")
		}
		methods = append(methods,
			ssh.Password(cred.Secret),
			ssh.KeyboardInteractive(func(user, instruction string, questions []string, echos []bool) ([]string, error) {
				answers := make([]string, len(questions))
				for i := range questions {
					answers[i] = cred.Secret
				}
				return answers, nil
			}),
		)
	case vault.KindSSHKey:
		if strings.TrimSpace(cred.Secret) == "" {
			return nil, username, errors.New("Vault SSH key credential is empty")
		}
		var signer ssh.Signer
		if cred.Passphrase != "" {
			signer, err = ssh.ParsePrivateKeyWithPassphrase([]byte(cred.Secret), []byte(cred.Passphrase))
		} else {
			signer, err = ssh.ParsePrivateKey([]byte(cred.Secret))
		}
		if err != nil {
			return nil, username, fmt.Errorf("invalid SSH key in Vault: %w", err)
		}
		methods = append(methods, ssh.PublicKeys(signer))
	default:
		return nil, username, fmt.Errorf("credential kind %q cannot be used for SSH", cred.Kind)
	}
	return methods, username, nil
}

func parseDim(raw string, fallback int) int {
	if raw == "" {
		return fallback
	}
	n, err := strconv.Atoi(raw)
	if err != nil {
		return fallback
	}
	return clampDim(n)
}

func clampDim(n int) int {
	if n < 10 {
		return 10
	}
	if n > 500 {
		return 500
	}
	return n
}
