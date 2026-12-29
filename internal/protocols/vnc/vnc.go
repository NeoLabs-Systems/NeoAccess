package vncproto

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/des"
	"crypto/md5"
	"crypto/rand"
	_ "embed"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"math/big"
	"net"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neoaccess/internal/sessions"
	"github.com/NeoLabs-Systems/neolabs-go/wsgate"
	"github.com/coder/websocket"
	"github.com/google/uuid"
)

//go:embed viewer.html
var viewerHTML []byte

// Gateway terminates VNC (RFB 3.8) and Apple Remote Desktop (RFB 3.889 / DH-Auth)
// on the server side and streams RGBA framebuffer rectangles over WebSocket.
type Gateway struct {
	gate     *wsgate.Gate
	hosts    *hosts.Service
	registry *sessions.Registry
	ext      *extensions.Registry
	log      *slog.Logger
}

// NewGateway creates a VNC/ARD gateway.
func NewGateway(gate *wsgate.Gate, hostsSvc *hosts.Service, registry *sessions.Registry, log *slog.Logger) *Gateway {
	return &Gateway{
		gate:     gate,
		hosts:    hostsSvc,
		registry: registry,
		log:      log,
	}
}

// SetExtensions attaches the extension registry for session lifecycle hooks.
func (g *Gateway) SetExtensions(ext *extensions.Registry) {
	g.ext = ext
}

// Register mounts the VNC/ARD WebSocket proxy and embedded Canvas viewer.
func (g *Gateway) Register(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /ws/vnc/{hostId}", g.handleWS)
	mux.HandleFunc("GET /viewer/vnc/{hostId}", authSvc.RequireAuth(g.handleViewer))
}

func (g *Gateway) handleViewer(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write(viewerHTML)
}

type clientInput struct {
	Type   string `json:"type"`
	X      uint16 `json:"x"`
	Y      uint16 `json:"y"`
	Mask   uint8  `json:"mask"`
	Keysym uint32 `json:"keysym"`
	Down   bool   `json:"down"`
}

func (g *Gateway) handleWS(w http.ResponseWriter, r *http.Request) {
	userID, ok := g.gate.Admit(w, r)
	if !ok {
		return
	}
	hostID := r.PathValue("hostId")
	target, err := g.hosts.ResolveByID(r.Context(), userID, hostID)
	if err != nil {
		http.Error(w, "Host not found", http.StatusNotFound)
		return
	}
	if !target.HasProtocol(hosts.ProtoVNC) && !target.HasProtocol(hosts.ProtoARD) {
		http.Error(w, "Host is not VNC or ARD", http.StatusBadRequest)
		return
	}

	ws, err := g.gate.Accept(w, r)
	if err != nil {
		return
	}
	defer ws.Terminate()

	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	go ws.KeepAlive(ctx, 25*time.Second)

	vncPort := target.ProtocolPort(hosts.ProtoVNC, 5900)
	_ = ws.SendJSON(map[string]any{
		"type":   "status",
		"status": "connecting",
		"detail": fmt.Sprintf("Verbinde zu %s:%d...", target.Hostname, vncPort),
	})

	addr := net.JoinHostPort(target.Hostname, strconv.Itoa(vncPort))
	tcpConn, err := (&net.Dialer{Timeout: 10 * time.Second}).DialContext(ctx, "tcp", addr)
	if err != nil {
		_ = ws.SendJSON(map[string]any{"type": "error", "message": fmt.Sprintf("TCP-Verbindung fehlgeschlagen: %v", err)})
		ws.Close(websocket.StatusNormalClosure, "dial failed")
		return
	}
	defer tcpConn.Close()

	fbW, fbH, desktopName, err := rfbHandshake(tcpConn, target.Username, target.AuthSecret)
	if err != nil {
		_ = ws.SendJSON(map[string]any{"type": "error", "message": fmt.Sprintf("VNC/ARD Handshake fehlgeschlagen: %v", err)})
		ws.Close(websocket.StatusNormalClosure, "handshake failed")
		return
	}

	// Request 32-bit RGBX (little-endian) pixel format & Raw encoding so the browser canvas can render directly.
	if err := rfbSetPixelFormatAndEncodings(tcpConn); err != nil {
		_ = ws.SendJSON(map[string]any{"type": "error", "message": err.Error()})
		return
	}

	sessionID := uuid.NewString()
	g.hosts.RecordConnected(context.Background(), userID, target.ID, "")
	g.registry.Track(context.Background(), sessions.ActiveSession{
		ID:         sessionID,
		UserID:     userID,
		HostID:     target.ID,
		HostName:   target.Name,
		Protocol:   target.Protocol,
		RemoteAddr: ws.RemoteAddr(),
	})
	defer g.registry.Untrack(context.Background(), sessionID)

	if g.ext != nil {
		ev := extensions.SessionEvent{
			SessionID: sessionID,
			UserID:    userID,
			HostID:    target.ID,
			HostName:  target.Name,
			Protocol:  target.Protocol,
			Cols:      int(fbW),
			Rows:      int(fbH),
		}
		g.ext.EmitSessionStart(context.Background(), ev)
		defer func() {
			ev.Timestamp = time.Now().UTC()
			g.ext.EmitSessionEnd(context.Background(), ev)
		}()
	}

	_ = ws.SendJSON(map[string]any{
		"type":   "init",
		"width":  fbW,
		"height": fbH,
		"name":   desktopName,
	})

	viewOnly, _ := target.Config["viewOnly"].(bool)

	// Request initial full framebuffer, then incremental updates.
	_ = rfbRequestUpdate(tcpConn, false, 0, 0, fbW, fbH)

	// Server -> Client framebuffer loop
	go func() {
		defer cancel()
		for {
			msgType := make([]byte, 1)
			if _, err := io.ReadFull(tcpConn, msgType); err != nil {
				return
			}
			switch msgType[0] {
			case 0: // FramebufferUpdate
				var hdr [3]byte
				if _, err := io.ReadFull(tcpConn, hdr[:]); err != nil {
					return
				}
				numRects := int(binary.BigEndian.Uint16(hdr[1:3]))
				for i := 0; i < numRects; i++ {
					var rh [12]byte
					if _, err := io.ReadFull(tcpConn, rh[:]); err != nil {
						return
					}
					rx := binary.BigEndian.Uint16(rh[0:2])
					ry := binary.BigEndian.Uint16(rh[2:4])
					rw := binary.BigEndian.Uint16(rh[4:6])
					rhgt := binary.BigEndian.Uint16(rh[6:8])
					enc := int32(binary.BigEndian.Uint32(rh[8:12]))
					if enc != 0 { // Only Raw encoding requested
						return
					}
					nBytes := int(rw) * int(rhgt) * 4
					frame := make([]byte, 8+nBytes)
					binary.BigEndian.PutUint16(frame[0:2], rx)
					binary.BigEndian.PutUint16(frame[2:4], ry)
					binary.BigEndian.PutUint16(frame[4:6], rw)
					binary.BigEndian.PutUint16(frame[6:8], rhgt)
					if _, err := io.ReadFull(tcpConn, frame[8:]); err != nil {
						return
					}
					// Force alpha=255 for HTML5 Canvas ImageData.
					for p := 8 + 3; p < len(frame); p += 4 {
						frame[p] = 255
					}
					if err := ws.SendBinary(frame); err != nil {
						return
					}
				}
				_ = rfbRequestUpdate(tcpConn, true, 0, 0, fbW, fbH)
			case 1: // SetColourMapEntries
				var skip [5]byte
				if _, err := io.ReadFull(tcpConn, skip[:]); err != nil {
					return
				}
				n := int(binary.BigEndian.Uint16(skip[3:5]))
				if _, err := io.CopyN(io.Discard, tcpConn, int64(n*6)); err != nil {
					return
				}
			case 2: // Bell
			case 3: // ServerCutText
				var skip [7]byte
				if _, err := io.ReadFull(tcpConn, skip[:]); err != nil {
					return
				}
				n := int64(binary.BigEndian.Uint32(skip[3:7]))
				if _, err := io.CopyN(io.Discard, tcpConn, n); err != nil {
					return
				}
			default:
				return
			}
		}
	}()

	// Client -> Server input loop
	for {
		_, data, err := ws.Read(ctx)
		if err != nil {
			break
		}
		if viewOnly {
			continue
		}
		var inp clientInput
		if json.Unmarshal(data, &inp) != nil {
			continue
		}
		switch inp.Type {
		case "pointer":
			var msg [6]byte
			msg[0] = 5
			msg[1] = inp.Mask
			binary.BigEndian.PutUint16(msg[2:4], inp.X)
			binary.BigEndian.PutUint16(msg[4:6], inp.Y)
			_, _ = tcpConn.Write(msg[:])
		case "key":
			var msg [8]byte
			msg[0] = 4
			if inp.Down {
				msg[1] = 1
			}
			binary.BigEndian.PutUint32(msg[4:8], inp.Keysym)
			_, _ = tcpConn.Write(msg[:])
		}
	}
}

func rfbHandshake(c net.Conn, username, password string) (uint16, uint16, string, error) {
	var ver [12]byte
	if _, err := io.ReadFull(c, ver[:]); err != nil {
		return 0, 0, "", err
	}
	if !strings.HasPrefix(string(ver[:]), "RFB ") {
		return 0, 0, "", errors.New("not an RFB/VNC server")
	}
	if _, err := c.Write([]byte("RFB 003.008\n")); err != nil {
		return 0, 0, "", err
	}

	var count [1]byte
	if _, err := io.ReadFull(c, count[:]); err != nil {
		return 0, 0, "", err
	}
	if count[0] == 0 {
		return 0, 0, "", errors.New("server refused connection")
	}
	types := make([]byte, count[0])
	if _, err := io.ReadFull(c, types); err != nil {
		return 0, 0, "", err
	}

	// Pick supported auth: None (1), VNC Auth (2), or Apple Remote Desktop DH (30).
	chosen := byte(0)
	for _, pref := range []byte{1, 2, 30} {
		for _, t := range types {
			if t == pref {
				chosen = t
				break
			}
		}
		if chosen != 0 {
			break
		}
	}
	if chosen == 0 {
		return 0, 0, "", fmt.Errorf("no supported security type offered (%v)", types)
	}
	if _, err := c.Write([]byte{chosen}); err != nil {
		return 0, 0, "", err
	}

	switch chosen {
	case 1: // None
	case 2: // Standard VNC DES Challenge-Response
		var challenge [16]byte
		if _, err := io.ReadFull(c, challenge[:]); err != nil {
			return 0, 0, "", err
		}
		resp := vncDESEncrypt(password, challenge[:])
		if _, err := c.Write(resp); err != nil {
			return 0, 0, "", err
		}
	case 30: // Apple Remote Desktop Diffie-Hellman (macOS Screen Sharing)
		if err := ardDiffieHellmanAuth(c, username, password); err != nil {
			return 0, 0, "", err
		}
	}

	var secRes [4]byte
	if _, err := io.ReadFull(c, secRes[:]); err != nil {
		return 0, 0, "", err
	}
	if binary.BigEndian.Uint32(secRes[:]) != 0 {
		return 0, 0, "", errors.New("authentication rejected by VNC/ARD server")
	}

	// ClientInit (shared = 1)
	if _, err := c.Write([]byte{1}); err != nil {
		return 0, 0, "", err
	}

	// ServerInit
	var initHdr [24]byte
	if _, err := io.ReadFull(c, initHdr[:]); err != nil {
		return 0, 0, "", err
	}
	w := binary.BigEndian.Uint16(initHdr[0:2])
	h := binary.BigEndian.Uint16(initHdr[2:4])
	nameLen := binary.BigEndian.Uint32(initHdr[20:24])
	if nameLen > 4096 {
		nameLen = 4096
	}
	nameBuf := make([]byte, nameLen)
	if nameLen > 0 {
		if _, err := io.ReadFull(c, nameBuf); err != nil {
			return 0, 0, "", err
		}
	}
	return w, h, string(nameBuf), nil
}

func vncDESEncrypt(password string, challenge []byte) []byte {
	var key [8]byte
	for i := 0; i < 8 && i < len(password); i++ {
		b := password[i]
		// VNC reverses bit order in each key byte.
		var rev byte
		for bit := 0; bit < 8; bit++ {
			rev = (rev << 1) | (b & 1)
			b >>= 1
		}
		key[i] = rev
	}
	blk, _ := des.NewCipher(key[:])
	out := make([]byte, 16)
	blk.Encrypt(out[0:8], challenge[0:8])
	blk.Encrypt(out[8:16], challenge[8:16])
	return out
}

func ardDiffieHellmanAuth(c net.Conn, username, password string) error {
	var hdr [4]byte
	if _, err := io.ReadFull(c, hdr[:]); err != nil {
		return err
	}
	gen := new(big.Int).SetUint64(uint64(binary.BigEndian.Uint16(hdr[0:2])))
	keyLen := int(binary.BigEndian.Uint16(hdr[2:4]))
	if keyLen < 16 || keyLen > 1024 {
		return errors.New("invalid ARD DH key length")
	}
	primeBytes := make([]byte, keyLen)
	pubBytes := make([]byte, keyLen)
	if _, err := io.ReadFull(c, primeBytes); err != nil {
		return err
	}
	if _, err := io.ReadFull(c, pubBytes); err != nil {
		return err
	}

	prime := new(big.Int).SetBytes(primeBytes)
	serverPub := new(big.Int).SetBytes(pubBytes)

	privBytes := make([]byte, keyLen)
	if _, err := rand.Read(privBytes); err != nil {
		return err
	}
	priv := new(big.Int).SetBytes(privBytes)
	clientPub := new(big.Int).Exp(gen, priv, prime)
	shared := new(big.Int).Exp(serverPub, priv, prime)

	sharedPadded := padBigInt(shared, keyLen)
	aesKey := md5.Sum(sharedPadded)

	var credBlock [128]byte
	_, _ = rand.Read(credBlock[:])
	copy(credBlock[0:64], []byte(username))
	if len(username) < 64 {
		credBlock[len(username)] = 0
	}
	copy(credBlock[64:128], []byte(password))
	if len(password) < 64 {
		credBlock[64+len(password)] = 0
	}

	block, err := aes.NewCipher(aesKey[:])
	if err != nil {
		return err
	}
	enc := make([]byte, 128)
	// ARD uses AES-128-ECB across the 128-byte credential block.
	for off := 0; off < 128; off += block.BlockSize() {
		block.Encrypt(enc[off:off+16], credBlock[off:off+16])
	}
	_ = cipher.Block(block)

	resp := append(enc, padBigInt(clientPub, keyLen)...)
	_, err = c.Write(resp)
	return err
}

func padBigInt(n *big.Int, size int) []byte {
	b := n.Bytes()
	if len(b) >= size {
		return b[len(b)-size:]
	}
	out := make([]byte, size)
	copy(out[size-len(b):], b)
	return out
}

func rfbSetPixelFormatAndEncodings(c net.Conn) error {
	// SetPixelFormat: 32bpp, depth 24, little-endian, true-color, R@0 G@8 B@16 (matches HTML5 Canvas RGBA!)
	pf := [20]byte{
		0, 0, 0, 0,
		32, 24, 0, 1,
		0, 255, 0, 255, 0, 255,
		0, 8, 16,
		0, 0, 0,
	}
	if _, err := c.Write(pf[:]); err != nil {
		return err
	}
	// SetEncodings: 1 encoding = Raw (0)
	enc := [8]byte{2, 0, 0, 1, 0, 0, 0, 0}
	_, err := c.Write(enc[:])
	return err
}

func rfbRequestUpdate(c net.Conn, incremental bool, x, y, w, h uint16) error {
	var req [10]byte
	req[0] = 3
	if incremental {
		req[1] = 1
	}
	binary.BigEndian.PutUint16(req[2:4], x)
	binary.BigEndian.PutUint16(req[4:6], y)
	binary.BigEndian.PutUint16(req[6:8], w)
	binary.BigEndian.PutUint16(req[8:10], h)
	_, err := c.Write(req[:])
	return err
}
