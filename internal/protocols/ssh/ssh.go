package sshproto

import (
	"bytes"
	"context"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"mime"
	"net"
	"net/http"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neoaccess/internal/sessions"
	"github.com/NeoLabs-Systems/neoaccess/internal/vault"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/wsgate"
	"github.com/coder/websocket"
	"github.com/google/uuid"
	"golang.org/x/crypto/ssh"
)

//go:embed viewer.html
var sshViewerHTML []byte

//go:embed assets/*
var xtermAssets embed.FS

// Gateway bridges authenticated WebSocket connections to SSH PTY sessions
// and supports one-shot quick-exec for Snippets without an interactive shell.
type Gateway struct {
	gate     *wsgate.Gate
	auth     *auth.Service
	hosts    *hosts.Service
	vault    *vault.Service
	registry *sessions.Registry
	ext      *extensions.Registry
	log      *slog.Logger
}

// NewGateway creates an SSH WebSocket & Quick-Exec gateway.
func NewGateway(gate *wsgate.Gate, hostsSvc *hosts.Service, vaultSvc *vault.Service, registry *sessions.Registry, log *slog.Logger) *Gateway {
	return &Gateway{
		gate:     gate,
		hosts:    hostsSvc,
		vault:    vaultSvc,
		registry: registry,
		log:      log,
	}
}

// SetExtensions attaches the extension registry for session lifecycle hooks.
func (g *Gateway) SetExtensions(ext *extensions.Registry) {
	g.ext = ext
}

// Register mounts the SSH WebSocket, xterm.js viewer, and quick-exec endpoints on mux.
func (g *Gateway) Register(mux *http.ServeMux, authSvc *auth.Service) {
	g.auth = authSvc
	mux.HandleFunc("GET /ws/ssh/{hostId}", g.handleWS)
	mux.HandleFunc("GET /viewer/ssh/assets/{file}", g.handleAsset)
	mux.HandleFunc("GET /viewer/ssh/{hostId}", authSvc.RequireAuth(g.handleViewer))
	mux.HandleFunc("POST /api/hosts/{id}/exec", authSvc.RequireAuth(g.handleQuickExec))
}

func (g *Gateway) handleViewer(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write(sshViewerHTML)
}

func (g *Gateway) handleAsset(w http.ResponseWriter, r *http.Request) {
	name := filepath.Base(r.PathValue("file"))
	data, err := xtermAssets.ReadFile("assets/" + name)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	if ct := mime.TypeByExtension(filepath.Ext(name)); ct != "" {
		w.Header().Set("Content-Type", ct)
	}
	w.Header().Set("Cache-Control", "public, max-age=86400")
	_, _ = w.Write(data)
}

type controlMessage struct {
	Type string `json:"type"`
	Cols int    `json:"cols,omitempty"`
	Rows int    `json:"rows,omitempty"`
	Data string `json:"data,omitempty"`
}

// ExecResult captures the outcome of a non-interactive SSH command execution.
type ExecResult struct {
	OK         bool   `json:"ok"`
	ExitCode   int    `json:"exitCode"`
	Stdout     string `json:"stdout"`
	Stderr     string `json:"stderr"`
	DurationMs int64  `json:"durationMs"`
}

// DialHost opens an authenticated SSH client for a user-owned host using the
// gateway's shared credential resolution and TOFU host-key verification.
func (g *Gateway) DialHost(ctx context.Context, userID int64, target hosts.ResolvedHost) (*ssh.Client, string, error) {
	client, seenFP, err := g.dialSSH(ctx, userID, target)
	if err == nil {
		g.hosts.RecordConnected(context.Background(), userID, target.ID, seenFP)
	}
	return client, seenFP, err
}

// ExecHost runs a single command on a user-owned host over SSH, respecting ctx.
func (g *Gateway) ExecHost(ctx context.Context, userID int64, target hosts.ResolvedHost, command string) (ExecResult, error) {
	start := time.Now()
	client, _, err := g.DialHost(ctx, userID, target)
	if err != nil {
		return ExecResult{
			OK:         false,
			ExitCode:   -1,
			Stderr:     err.Error(),
			DurationMs: time.Since(start).Milliseconds(),
		}, err
	}
	defer client.Close()

	sess, err := client.NewSession()
	if err != nil {
		return ExecResult{
			OK:         false,
			ExitCode:   -1,
			Stderr:     err.Error(),
			DurationMs: time.Since(start).Milliseconds(),
		}, err
	}
	defer sess.Close()

	var stdout, stderr bytes.Buffer
	sess.Stdout = &stdout
	sess.Stderr = &stderr

	done := make(chan error, 1)
	go func() {
		done <- sess.Run(command)
	}()

	var runErr error
	select {
	case <-ctx.Done():
		_ = sess.Signal(ssh.SIGKILL)
		_ = sess.Close()
		runErr = ctx.Err()
	case runErr = <-done:
	}

	exitCode := 0
	if runErr != nil {
		exitCode = 1
		var exitErr *ssh.ExitError
		if errors.As(runErr, &exitErr) {
			exitCode = exitErr.ExitStatus()
		} else if stderr.Len() == 0 {
			stderr.WriteString(runErr.Error())
		}
	}
	return ExecResult{
		OK:         runErr == nil,
		ExitCode:   exitCode,
		Stdout:     stdout.String(),
		Stderr:     stderr.String(),
		DurationMs: time.Since(start).Milliseconds(),
	}, nil
}

func (g *Gateway) handleQuickExec(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	hostID := r.PathValue("id")

	var body struct {
		Command string `json:"command"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	cmd := strings.TrimSpace(body.Command)
	if cmd == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Command is required", "INVALID_COMMAND")
		return
	}

	target, err := g.hosts.ResolveByID(r.Context(), u.ID, hostID)
	if err != nil {
		httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
		return
	}
	if !target.HasProtocol(hosts.ProtoSSH) && !target.HasProtocol(hosts.ProtoProxmox) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Quick-Exec requires an SSH or Proxmox host", "UNSUPPORTED_PROTOCOL")
		return
	}

	start := time.Now()
	client, seenFP, err := g.dialSSH(r.Context(), u.ID, target)
	if err != nil {
		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"ok":         false,
			"exitCode":   -1,
			"stdout":     "",
			"stderr":     err.Error(),
			"durationMs": time.Since(start).Milliseconds(),
		})
		return
	}
	defer client.Close()
	g.hosts.RecordConnected(context.Background(), u.ID, target.ID, seenFP)

	sess, err := client.NewSession()
	if err != nil {
		httpx.Error(w, http.StatusBadGateway, "Failed to open SSH session: "+err.Error())
		return
	}
	defer sess.Close()

	var stdout, stderr bytes.Buffer
	sess.Stdout = &stdout
	sess.Stderr = &stderr

	runErr := sess.Run(cmd)
	exitCode := 0
	if runErr != nil {
		exitCode = 1
		var exitErr *ssh.ExitError
		if errors.As(runErr, &exitErr) {
			exitCode = exitErr.ExitStatus()
		} else if stderr.Len() == 0 {
			stderr.WriteString(runErr.Error())
		}
	}

	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"ok":         exitCode == 0,
		"exitCode":   exitCode,
		"stdout":     stdout.String(),
		"stderr":     stderr.String(),
		"durationMs": time.Since(start).Milliseconds(),
	})
}

func (g *Gateway) handleWS(w http.ResponseWriter, r *http.Request) {
	userID, ok := g.gate.Admit(w, r)
	if !ok {
		return
	}
	if g.auth.ActiveUserID(r) != userID {
		w.WriteHeader(http.StatusUnauthorized)
		return
	}

	hostID := r.PathValue("hostId")
	target, err := g.hosts.ResolveByID(r.Context(), userID, hostID)
	if err != nil {
		http.Error(w, "Host not found", http.StatusNotFound)
		return
	}
	if !target.HasProtocol(hosts.ProtoSSH) && !target.HasProtocol(hosts.ProtoProxmox) {
		http.Error(w, "Host does not support SSH", http.StatusBadRequest)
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
	go g.auth.WatchSession(ctx, r, cancel)
	go conn.KeepAlive(ctx, 25*time.Second)

	sshPort := resolveSSHPort(target)
	_ = conn.SendJSON(map[string]any{
		"type":   "status",
		"status": "connecting",
		"detail": fmt.Sprintf("Connecting to %s:%d...", target.Hostname, sshPort),
	})

	sshClient, seenFingerprint, err := g.dialSSH(ctx, userID, target)
	if err != nil {
		_ = conn.SendJSON(map[string]any{
			"type":    "error",
			"message": err.Error(),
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

	// Optional startup command configured on host.
	if startup, ok := target.Config["startupCommand"].(string); ok && strings.TrimSpace(startup) != "" {
		_, _ = io.WriteString(stdin, strings.TrimSpace(startup)+"\n")
	}
	// Optional session-specific command (e.g. Proxmox LXC/VM console via pct enter / qm terminal).
	if cmd := strings.TrimSpace(r.URL.Query().Get("cmd")); cmd != "" {
		_, _ = io.WriteString(stdin, cmd+"\n")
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

	if g.ext != nil {
		ev := extensions.SessionEvent{
			SessionID: sessionID,
			UserID:    userID,
			HostID:    target.ID,
			HostName:  target.Name,
			Protocol:  hosts.ProtoSSH,
			Cols:      cols,
			Rows:      rows,
		}
		g.ext.EmitSessionStart(context.Background(), ev)
		defer func() {
			ev.Timestamp = time.Now().UTC()
			g.ext.EmitSessionEnd(context.Background(), ev)
		}()
	}

	_ = conn.SendJSON(map[string]any{
		"type":        "status",
		"status":      "connected",
		"sessionId":   sessionID,
		"fingerprint": seenFingerprint,
	})

	pipeOutput := func(streamName string, src io.Reader) {
		buf := make([]byte, 8192)
		for {
			n, rerr := src.Read(buf)
			if n > 0 {
				chunk := make([]byte, n)
				copy(chunk, buf[:n])
				if g.ext != nil {
					g.ext.EmitSessionChunk(context.Background(), extensions.ChunkEvent{
						SessionID: sessionID,
						UserID:    userID,
						Protocol:  hosts.ProtoSSH,
						Stream:    streamName,
						Data:      chunk,
					})
				}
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

	go pipeOutput("stdout", stdout)
	go pipeOutput("stderr", stderr)

	doneCh := make(chan error, 1)
	go func() {
		doneCh <- sshSess.Wait()
		cancel()
	}()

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

func resolveSSHPort(target hosts.ResolvedHost) int {
	return target.ProtocolPort(hosts.ProtoSSH, 22)
}

func resolveSSHUser(target hosts.ResolvedHost, fallback string) string {
	if target.Protocol == hosts.ProtoProxmox {
		if u, ok := target.Config["sshUser"].(string); ok && strings.TrimSpace(u) != "" {
			return strings.TrimSpace(u)
		}
		// Strip Proxmox realm/token suffix like "root@pam!neoaccess" -> "root"
		u := strings.TrimSpace(fallback)
		if idx := strings.IndexAny(u, "@!"); idx > 0 {
			u = u[:idx]
		}
		if u != "" {
			return u
		}
		return "root"
	}
	if strings.TrimSpace(fallback) != "" {
		return strings.TrimSpace(fallback)
	}
	return "root"
}

// Dial establishes an authenticated SSH connection to target.
func (g *Gateway) Dial(ctx context.Context, userID int64, target hosts.ResolvedHost) (*ssh.Client, string, error) {
	return g.dialSSH(ctx, userID, target)
}

func (g *Gateway) dialSSH(ctx context.Context, userID int64, target hosts.ResolvedHost) (*ssh.Client, string, error) {
	authMethods, username, err := g.buildAuth(ctx, userID, target)
	if err != nil {
		return nil, "", err
	}
	username = resolveSSHUser(target, username)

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

	addr := net.JoinHostPort(target.Hostname, strconv.Itoa(resolveSSHPort(target)))
	client, err := ssh.Dial("tcp", addr, clientCfg)
	if err != nil {
		return nil, "", fmt.Errorf("SSH connection failed: %v", err)
	}
	return client, seenFingerprint, nil
}

func (g *Gateway) buildAuth(ctx context.Context, userID int64, target hosts.ResolvedHost) ([]ssh.AuthMethod, string, error) {
	username := strings.TrimSpace(target.Username)

	// 1. Prefer inline host credentials (password or SSH key stored directly on host).
	if target.HasAuthSecret && target.AuthSecret != "" {
		switch target.AuthType {
		case hosts.AuthPassword:
			return passwordAuth(target.AuthSecret), username, nil
		case hosts.AuthSSHKey:
			signer, err := parseKey(target.AuthSecret, target.AuthPassphrase)
			if err != nil {
				return nil, username, fmt.Errorf("invalid SSH private key: %w", err)
			}
			return []ssh.AuthMethod{ssh.PublicKeys(signer)}, username, nil
		}
	}

	// 2. Fallback to linked Vault credential if present.
	if target.CredentialID != nil && *target.CredentialID != "" {
		cred, err := g.vault.Resolve(ctx, userID, *target.CredentialID)
		if err != nil {
			return nil, username, errors.New("linked credential could not be loaded")
		}
		if username == "" {
			username = strings.TrimSpace(cred.Username)
		}
		switch cred.Kind {
		case vault.KindPassword:
			if cred.Secret == "" {
				return nil, username, errors.New("password credential is empty")
			}
			return passwordAuth(cred.Secret), username, nil
		case vault.KindSSHKey:
			signer, err := parseKey(cred.Secret, cred.Passphrase)
			if err != nil {
				return nil, username, fmt.Errorf("invalid SSH key: %w", err)
			}
			return []ssh.AuthMethod{ssh.PublicKeys(signer)}, username, nil
		}
	}

	return nil, username, errors.New("keine Authentifizierung hinterlegt – bitte Passwort oder SSH-Key beim Server eintragen")
}

func passwordAuth(secret string) []ssh.AuthMethod {
	return []ssh.AuthMethod{
		ssh.Password(secret),
		ssh.KeyboardInteractive(func(user, instruction string, questions []string, echos []bool) ([]string, error) {
			answers := make([]string, len(questions))
			for i := range questions {
				answers[i] = secret
			}
			return answers, nil
		}),
	}
}

func parseKey(pemStr, passphrase string) (ssh.Signer, error) {
	if passphrase != "" {
		return ssh.ParsePrivateKeyWithPassphrase([]byte(pemStr), []byte(passphrase))
	}
	return ssh.ParsePrivateKey([]byte(pemStr))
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
