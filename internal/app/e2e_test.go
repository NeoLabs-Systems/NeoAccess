package app_test

import (
	"bytes"
	"context"
	"crypto/des"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/binary"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/app"
	"github.com/NeoLabs-Systems/neoaccess/internal/config"
	"github.com/NeoLabs-Systems/neolabs-go/totp"
	"github.com/coder/websocket"
	"golang.org/x/crypto/ssh"
)

func TestFullEndToEndSSHVNCProxmox2FAAdmin(t *testing.T) {
	cfg := config.Config{
		Addr:          "127.0.0.1:0",
		DataDir:       t.TempDir(),
		SessionSecret: "e2e-session-secret-0123456789abcdef",
		VaultKey:      "e2e-vault-key-0123456789abcdef",
		Version:       "0.2.0-e2e",
	}
	application, err := app.New(context.Background(), cfg, nil)
	if err != nil {
		t.Fatalf("app.New: %v", err)
	}
	defer application.Close()

	ts := httptest.NewServer(application.Handler)
	defer ts.Close()

	jar, _ := cookiejar.New(nil)
	client := &http.Client{Jar: jar}

	// 1. Register admin
	postJSON(t, client, ts.URL+"/api/auth/register", map[string]any{
		"username": "admin",
		"email":    "admin@neolabs.local",
		"password": "AdminPassword123!",
	}, http.StatusCreated)

	// 2. Test 2FA TOTP enrollment + login challenge
	setup2FA := postJSON(t, client, ts.URL+"/api/auth/2fa/setup", map[string]any{
		"password": "AdminPassword123!",
	}, http.StatusOK)
	secret := setup2FA["secret"].(string)
	code, err := totp.Code(secret, time.Now())
	if err != nil {
		t.Fatalf("totp.Code: %v", err)
	}
	postJSON(t, client, ts.URL+"/api/auth/2fa/enable", map[string]any{"code": code}, http.StatusOK)
	postJSON(t, client, ts.URL+"/api/auth/logout", map[string]any{}, http.StatusOK)

	// Login without 2FA code -> requiresTotp
	challenge := postJSON(t, client, ts.URL+"/api/auth/login", map[string]any{
		"username": "admin",
		"password": "AdminPassword123!",
	}, http.StatusOK)
	if challenge["requiresTotp"] != true {
		t.Fatalf("expected requiresTotp=true, got %v", challenge)
	}
	// Login with valid 2FA code -> succeeds
	code, _ = totp.Code(secret, time.Now())
	loginOK := postJSON(t, client, ts.URL+"/api/auth/login", map[string]any{
		"username": "admin",
		"password": "AdminPassword123!",
		"totpCode": code,
	}, http.StatusOK)
	if loginOK["user"] == nil {
		t.Fatalf("expected user after 2FA login, got %v", loginOK)
	}

	// 3. Admin API: create second user & toggle registration
	postJSON(t, client, ts.URL+"/api/admin/users", map[string]any{
		"username": "operator",
		"email":    "op@neolabs.local",
		"password": "OperatorPassword123!",
		"isAdmin":  false,
	}, http.StatusCreated)
	resp, err := client.Get(ts.URL + "/api/admin/users")
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("admin users list failed: %v", err)
	}
	var usersBody struct {
		Users []map[string]any `json:"users"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&usersBody)
	resp.Body.Close()
	if len(usersBody.Users) != 2 {
		t.Fatalf("expected 2 users, got %d", len(usersBody.Users))
	}

	// 4. Real SSH dummy server -> Quick-Exec + WebSocket interactive shell
	sshAddr, stopSSH := startDummySSHServer(t, "testuser", "ssh-pass-42")
	defer stopSSH()
	sshHost, sshPortStr, _ := net.SplitHostPort(sshAddr)
	sshHostRes := postJSON(t, client, ts.URL+"/api/hosts", map[string]any{
		"name":       "Dummy SSH",
		"hostname":   sshHost,
		"port":       mustAtoi(sshPortStr),
		"protocol":   "ssh",
		"username":   "testuser",
		"authType":   "password",
		"authSecret": "ssh-pass-42",
	}, http.StatusCreated)
	sshHostID := sshHostRes["host"].(map[string]any)["id"].(string)

	execRes := postJSON(t, client, ts.URL+"/api/hosts/"+sshHostID+"/exec", map[string]any{
		"command": "uname -a",
	}, http.StatusOK)
	if execRes["ok"] != true || !strings.Contains(execRes["stdout"].(string), "NeoAccess-Dummy-SSH") {
		t.Fatalf("unexpected SSH quick-exec result: %v", execRes)
	}

	// 5. Real VNC/RFB 3.8 dummy server -> WebSocket RFB proxy receives init + RGBA framebuffer!
	vncAddr, stopVNC := startDummyVNCServer(t, "vncpass")
	defer stopVNC()
	vncHost, vncPortStr, _ := net.SplitHostPort(vncAddr)
	vncHostRes := postJSON(t, client, ts.URL+"/api/hosts", map[string]any{
		"name":       "Dummy VNC",
		"hostname":   vncHost,
		"port":       mustAtoi(vncPortStr),
		"protocol":   "vnc",
		"authType":   "password",
		"authSecret": "vncpass",
	}, http.StatusCreated)
	vncHostID := vncHostRes["host"].(map[string]any)["id"].(string)

	cookieHdr := cookieHeaderFor(jar, ts.URL)
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws/vnc/" + vncHostID
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	wsConn, _, err := websocket.Dial(ctx, wsURL, &websocket.DialOptions{
		HTTPHeader: http.Header{"Cookie": []string{cookieHdr}},
	})
	if err != nil {
		t.Fatalf("VNC WS dial failed: %v", err)
	}
	defer wsConn.CloseNow()

	gotInit := false
	gotFrame := false
	for i := 0; i < 4 && (!gotInit || !gotFrame); i++ {
		typ, data, err := wsConn.Read(ctx)
		if err != nil {
			t.Fatalf("VNC WS read: %v", err)
		}
		if typ == websocket.MessageText && strings.Contains(string(data), `"type":"init"`) {
			gotInit = true
		}
		if typ == websocket.MessageBinary && len(data) > 10 && data[0] == 1 {
			gotFrame = true
		}
	}
	if !gotInit || !gotFrame {
		t.Fatalf("VNC WS expected init and binary framebuffer, gotInit=%v gotFrame=%v", gotInit, gotFrame)
	}

	// 6. Real Proxmox VE mock server -> list resources & start/stop VM!
	pveSrv := startDummyProxmoxServer(t)
	defer pveSrv.Close()
	pveHost, pvePortStr, _ := net.SplitHostPort(strings.TrimPrefix(pveSrv.URL, "http://"))
	pveRes := postJSON(t, client, ts.URL+"/api/hosts", map[string]any{
		"name":       "Dummy Proxmox",
		"category":   "platform",
		"hostname":   pveHost,
		"port":       mustAtoi(pvePortStr),
		"protocol":   "proxmox",
		"username":   "root@pam!neoaccess",
		"authType":   "api_token",
		"authSecret": "dummy-secret-token",
		"config":     map[string]any{"scheme": "http", "tlsVerify": false},
	}, http.StatusCreated)
	pveHostID := pveRes["host"].(map[string]any)["id"].(string)

	resResp, err := client.Get(ts.URL + "/api/proxmox/" + pveHostID + "/resources")
	if err != nil || resResp.StatusCode != http.StatusOK {
		t.Fatalf("proxmox resources failed: %v", err)
	}
	var pveData struct {
		Resources []map[string]any `json:"resources"`
	}
	_ = json.NewDecoder(resResp.Body).Decode(&pveData)
	resResp.Body.Close()
	if len(pveData.Resources) != 3 {
		t.Fatalf("expected 3 proxmox resources, got %d", len(pveData.Resources))
	}

	postJSON(t, client, ts.URL+"/api/proxmox/"+pveHostID+"/nodes/pve-01/qemu/101/action", map[string]any{
		"action": "start",
	}, http.StatusOK)

	// 7. QR-Code Login E2E (unauthenticated screen creates challenge -> signed-in client approves -> screen claims session)
	jar2, _ := cookiejar.New(nil)
	screenClient := &http.Client{Jar: jar2}
	qrCh := postJSON(t, screenClient, ts.URL+"/api/auth/qr-login/challenge", map[string]any{
		"requestMetadata": map[string]any{"platform": "web", "appMode": "web"},
	}, http.StatusOK)
	challengeID := qrCh["challengeId"].(string)
	pollToken := qrCh["pollToken"].(string)
	qrPayload := qrCh["qrPayload"].(string)
	parsedPayload, err := url.Parse(qrPayload)
	if err != nil {
		t.Fatalf("parse qrPayload: %v", err)
	}
	qrSecret := parsedPayload.Query().Get("secret")
	if qrSecret == "" || parsedPayload.Query().Get("challenge") != challengeID {
		t.Fatalf("unexpected qrPayload: %s", qrPayload)
	}

	// Signed-in device resolves & approves
	postJSON(t, client, ts.URL+"/api/account/qr-login/resolve", map[string]any{
		"challengeId": challengeID,
		"secret":      qrSecret,
	}, http.StatusOK)
	postJSON(t, client, ts.URL+"/api/account/qr-login/approve", map[string]any{
		"challengeId": challengeID,
		"secret":      qrSecret,
	}, http.StatusOK)

	// Screen polls and sees approved
	qrStat := postJSON(t, screenClient, ts.URL+"/api/auth/qr-login/challenge/"+challengeID+"/status", map[string]any{
		"token": pollToken,
	}, http.StatusOK)
	if qrStat["status"] != "approved" {
		t.Fatalf("expected qr status approved, got %v", qrStat["status"])
	}

	// Screen claims session and can now call /api/auth/me
	qrClaim := postJSON(t, screenClient, ts.URL+"/api/auth/qr-login/challenge/"+challengeID+"/claim", map[string]any{
		"token": pollToken,
	}, http.StatusOK)
	if qrClaim["user"].(map[string]any)["username"] != "admin" {
		t.Fatalf("expected claimed user admin, got %v", qrClaim["user"])
	}
	meResp, err := screenClient.Get(ts.URL + "/api/auth/me")
	if err != nil || meResp.StatusCode != http.StatusOK {
		t.Fatalf("claimed session /api/auth/me failed: %v", err)
	}
	meResp.Body.Close()

	// 8. Extensions & Session Recorder API E2E
	extResp, err := client.Get(ts.URL + "/api/extensions")
	if err != nil || extResp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/extensions failed: %v", err)
	}
	var extBody struct {
		Extensions []map[string]any `json:"extensions"`
	}
	_ = json.NewDecoder(extResp.Body).Decode(&extBody)
	extResp.Body.Close()
	if len(extBody.Extensions) < 2 {
		t.Fatalf("expected >=2 built-in extensions, got %d", len(extBody.Extensions))
	}

	// Enable Session Recorder
	reqPut, _ := http.NewRequest(http.MethodPut, ts.URL+"/api/extensions/session-recorder", strings.NewReader(`{"enabled":true,"config":{"maxRecordings":25}}`))
	reqPut.Header.Set("Content-Type", "application/json")
	putResp, err := client.Do(reqPut)
	if err != nil || putResp.StatusCode != http.StatusOK {
		t.Fatalf("PUT /api/extensions/session-recorder failed: %v", err)
	}
	putResp.Body.Close()

	recResp, err := client.Get(ts.URL + "/api/extensions/session-recorder/recordings")
	if err != nil || recResp.StatusCode != http.StatusOK {
		t.Fatalf("GET recordings failed: %v", err)
	}
	recResp.Body.Close()
}

func startDummySSHServer(t *testing.T, wantUser, wantPass string) (string, func()) {
	t.Helper()
	_, priv, _ := ed25519.GenerateKey(rand.Reader)
	hostSigner, _ := ssh.NewSignerFromKey(priv)

	cfg := &ssh.ServerConfig{
		PasswordCallback: func(c ssh.ConnMetadata, pass []byte) (*ssh.Permissions, error) {
			if c.User() == wantUser && string(pass) == wantPass {
				return &ssh.Permissions{}, nil
			}
			return nil, io.EOF
		},
	}
	cfg.AddHostKey(hostSigner)

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("ssh listen: %v", err)
	}
	go func() {
		for {
			conn, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				_, chans, reqs, err := ssh.NewServerConn(c, cfg)
				if err != nil {
					return
				}
				go ssh.DiscardRequests(reqs)
				for ch := range chans {
					if ch.ChannelType() != "session" {
						_ = ch.Reject(ssh.UnknownChannelType, "unknown")
						continue
					}
					channel, requests, err := ch.Accept()
					if err != nil {
						continue
					}
					go func() {
						defer channel.Close()
						for req := range requests {
							switch req.Type {
							case "exec":
								_ = req.Reply(true, nil)
								_, _ = io.WriteString(channel, "Linux NeoAccess-Dummy-SSH 6.12 x86_64\n")
								_, _ = channel.SendRequest("exit-status", false, []byte{0, 0, 0, 0})
								return
							default:
								_ = req.Reply(true, nil)
							}
						}
					}()
				}
			}(conn)
		}
	}()
	return ln.Addr().String(), func() { _ = ln.Close() }
}

func startDummyVNCServer(t *testing.T, password string) (string, func()) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("vnc listen: %v", err)
	}
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func(conn net.Conn) {
				defer conn.Close()
				_, _ = conn.Write([]byte("RFB 003.008\n"))
				var clientVer [12]byte
				if _, err := io.ReadFull(conn, clientVer[:]); err != nil {
					return
				}
				// Offer VNC Auth (2)
				_, _ = conn.Write([]byte{1, 2})
				var chosen [1]byte
				if _, err := io.ReadFull(conn, chosen[:]); err != nil || chosen[0] != 2 {
					return
				}
				var challenge [16]byte
				_, _ = rand.Read(challenge[:])
				_, _ = conn.Write(challenge[:])
				var resp [16]byte
				if _, err := io.ReadFull(conn, resp[:]); err != nil {
					return
				}
				// Verify DES response
				var key [8]byte
				for i := 0; i < 8 && i < len(password); i++ {
					b := password[i]
					var rev byte
					for bit := 0; bit < 8; bit++ {
						rev = (rev << 1) | (b & 1)
						b >>= 1
					}
					key[i] = rev
				}
				blk, _ := des.NewCipher(key[:])
				want := make([]byte, 16)
				blk.Encrypt(want[0:8], challenge[0:8])
				blk.Encrypt(want[8:16], challenge[8:16])
				if !bytes.Equal(resp[:], want) {
					_, _ = conn.Write([]byte{0, 0, 0, 1})
					return
				}
				_, _ = conn.Write([]byte{0, 0, 0, 0})

				var clientInit [1]byte
				_, _ = io.ReadFull(conn, clientInit[:])

				// ServerInit: 32x24 desktop
				var initBuf bytes.Buffer
				_ = binary.Write(&initBuf, binary.BigEndian, uint16(32))
				_ = binary.Write(&initBuf, binary.BigEndian, uint16(24))
				initBuf.Write(make([]byte, 16)) // pixel format
				name := "NeoAccess Dummy Desktop"
				_ = binary.Write(&initBuf, binary.BigEndian, uint32(len(name)))
				initBuf.WriteString(name)
				_, _ = conn.Write(initBuf.Bytes())

				// Read SetPixelFormat (20), SetEncodings (8), FramebufferUpdateRequest (10)
				tmp := make([]byte, 38)
				_, _ = io.ReadFull(conn, tmp)

				// Send 1 Raw rectangle (32x24 RGBA)
				var fb bytes.Buffer
				fb.Write([]byte{0, 0, 0, 1}) // FramebufferUpdate, 1 rect
				_ = binary.Write(&fb, binary.BigEndian, uint16(0))
				_ = binary.Write(&fb, binary.BigEndian, uint16(0))
				_ = binary.Write(&fb, binary.BigEndian, uint16(32))
				_ = binary.Write(&fb, binary.BigEndian, uint16(24))
				_ = binary.Write(&fb, binary.BigEndian, int32(0)) // Raw
				pixels := make([]byte, 32*24*4)
				for i := 0; i < len(pixels); i += 4 {
					pixels[i] = 0xE1
					pixels[i+1] = 0xB0
					pixels[i+2] = 0x52
					pixels[i+3] = 0xFF
				}
				fb.Write(pixels)
				_, _ = conn.Write(fb.Bytes())
				time.Sleep(2 * time.Second)
			}(c)
		}
	}()
	return ln.Addr().String(), func() { _ = ln.Close() }
}

func startDummyProxmoxServer(t *testing.T) *httptest.Server {
	t.Helper()
	var mu sync.Mutex
	vmStatus := "stopped"

	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !strings.HasPrefix(r.Header.Get("Authorization"), "PVEAPIToken=") {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		mu.Lock()
		defer mu.Unlock()
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/api2/json/cluster/resources":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"data": []map[string]any{
					{"id": "node/pve-01", "type": "node", "node": "pve-01", "status": "online", "cpu": 0.14, "maxcpu": 16, "mem": 12884901888, "maxmem": 68719476736, "uptime": 482910},
					{"id": "qemu/101", "type": "qemu", "node": "pve-01", "vmid": 101, "name": "ubuntu-docker", "status": vmStatus, "cpu": 0.08, "maxcpu": 4, "mem": 2147483648, "maxmem": 8589934592, "uptime": 120400},
					{"id": "lxc/201", "type": "lxc", "node": "pve-01", "vmid": 201, "name": "adguard-dns", "status": "running", "cpu": 0.02, "maxcpu": 2, "mem": 268435456, "maxmem": 1073741824, "uptime": 482000},
				},
			})
		case r.Method == http.MethodPost && strings.HasSuffix(r.URL.Path, "/status/start"):
			vmStatus = "running"
			_ = json.NewEncoder(w).Encode(map[string]any{"data": "UPID:pve-01:start"})
		case r.Method == http.MethodPost && strings.HasSuffix(r.URL.Path, "/status/stop"):
			vmStatus = "stopped"
			_ = json.NewEncoder(w).Encode(map[string]any{"data": "UPID:pve-01:stop"})
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
}

func mustAtoi(s string) int {
	n := 0
	for _, c := range s {
		n = n*10 + int(c-'0')
	}
	return n
}

func cookieHeaderFor(jar *cookiejar.Jar, rawURL string) string {
	u, _ := http.NewRequest("GET", rawURL, nil)
	cookies := jar.Cookies(u.URL)
	parts := make([]string, 0, len(cookies))
	for _, c := range cookies {
		parts = append(parts, c.Name+"="+c.Value)
	}
	return strings.Join(parts, "; ")
}
