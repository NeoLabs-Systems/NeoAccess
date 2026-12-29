package main

import (
	"bytes"
	"crypto/des"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"

	"golang.org/x/crypto/ssh"
)

// Starts three local dummy targets for live NeoAccess E2E testing:
//   - SSH server on 127.0.0.1:2222 (user: root, pass: demo-ssh)
//   - VNC/RFB 3.8 server on 127.0.0.1:5901 (pass: demo-vnc, 640x360 NeoLabs test pattern)
//   - Proxmox VE Mock API on 127.0.0.1:8006 (token: root@pam!neoaccess=demo-pve-token)
func main() {
	go runSSH("127.0.0.1:2222", "root", "demo-ssh")
	go runVNC("127.0.0.1:5901", "demo-vnc")
	runProxmox("127.0.0.1:8006")
}

func runSSH(addr, wantUser, wantPass string) {
	_, priv, _ := ed25519.GenerateKey(rand.Reader)
	signer, _ := ssh.NewSignerFromKey(priv)
	cfg := &ssh.ServerConfig{
		PasswordCallback: func(c ssh.ConnMetadata, pass []byte) (*ssh.Permissions, error) {
			if c.User() == wantUser && string(pass) == wantPass {
				return &ssh.Permissions{}, nil
			}
			return nil, fmt.Errorf("unauthorized")
		},
	}
	cfg.AddHostKey(signer)

	ln, err := net.Listen("tcp", addr)
	if err != nil {
		log.Fatalf("dummy ssh listen: %v", err)
	}
	log.Printf("Dummy SSH listening on %s", addr)
	for {
		conn, err := ln.Accept()
		if err != nil {
			continue
		}
		go handleSSHConn(conn, cfg)
	}
}

func handleSSHConn(c net.Conn, cfg *ssh.ServerConfig) {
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
				case "pty-req", "window-change":
					_ = req.Reply(true, nil)
				case "exec":
					_ = req.Reply(true, nil)
					cmd := ""
					if len(req.Payload) >= 4 {
						n := binary.BigEndian.Uint32(req.Payload[:4])
						if int(4+n) <= len(req.Payload) {
							cmd = string(req.Payload[4 : 4+n])
						}
					}
					_, _ = fmt.Fprintf(channel, "NeoAccess Dummy SSH Host (ubuntu-24.04)\nExecuted: %s\nStatus: OK (load 0.12, mem 2.4G/16G)\n", cmd)
					_, _ = channel.SendRequest("exit-status", false, []byte{0, 0, 0, 0})
					return
				case "shell":
					_ = req.Reply(true, nil)
					_, _ = io.WriteString(channel, "\r\n\x1b[33mWelcome to NeoAccess Demo SSH Server (Linux 6.12 x86_64)\x1b[0m\r\n")
					_, _ = io.WriteString(channel, "Type any command (e.g. uname -a, docker ps, exit).\r\n\r\n\x1b[32mroot@demo-ssh\x1b[0m:\x1b[34m~\x1b[0m# ")
					var line strings.Builder
					buf := make([]byte, 128)
					for {
						n, err := channel.Read(buf)
						if n > 0 {
							for _, b := range buf[:n] {
								if b == '\r' || b == '\n' {
									cmd := strings.TrimSpace(line.String())
									line.Reset()
									_, _ = io.WriteString(channel, "\r\n")
									if cmd == "exit" {
										return
									}
									if cmd != "" {
										_, _ = fmt.Fprintf(channel, "[demo-ssh] ok: %s\r\n", cmd)
									}
									_, _ = io.WriteString(channel, "\x1b[32mroot@demo-ssh\x1b[0m:\x1b[34m~\x1b[0m# ")
								} else if b == 127 || b == 8 {
									if line.Len() > 0 {
										s := line.String()
										line.Reset()
										line.WriteString(s[:len(s)-1])
										_, _ = io.WriteString(channel, "\b \b")
									}
								} else {
									line.WriteByte(b)
									_, _ = channel.Write([]byte{b})
								}
							}
						}
						if err != nil {
							return
						}
					}
				default:
					_ = req.Reply(false, nil)
				}
			}
		}()
	}
}

func runVNC(addr, password string) {
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		log.Fatalf("dummy vnc listen: %v", err)
	}
	log.Printf("Dummy VNC/RFB 3.8 listening on %s", addr)
	for {
		c, err := ln.Accept()
		if err != nil {
			continue
		}
		go handleVNCConn(c, password)
	}
}

func handleVNCConn(conn net.Conn, password string) {
	defer conn.Close()
	_, _ = conn.Write([]byte("RFB 003.008\n"))
	var clientVer [12]byte
	if _, err := io.ReadFull(conn, clientVer[:]); err != nil {
		return
	}
	_, _ = conn.Write([]byte{1, 2}) // VNC Auth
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

	const w, h = uint16(640), uint16(360)
	var initBuf bytes.Buffer
	_ = binary.Write(&initBuf, binary.BigEndian, w)
	_ = binary.Write(&initBuf, binary.BigEndian, h)
	initBuf.Write(make([]byte, 16))
	name := "Mac Studio · Demo Desktop (640x360)"
	_ = binary.Write(&initBuf, binary.BigEndian, uint32(len(name)))
	initBuf.WriteString(name)
	_, _ = conn.Write(initBuf.Bytes())

	// Read SetPixelFormat(20) + SetEncodings(8) + FramebufferUpdateRequest(10)
	tmp := make([]byte, 38)
	if _, err := io.ReadFull(conn, tmp); err != nil {
		return
	}

	// Render a crisp NeoLabs Deep Olive desktop mockup framebuffer with a top menu bar & window card
	pixels := make([]byte, int(w)*int(h)*4)
	for y := 0; y < int(h); y++ {
		for x := 0; x < int(w); x++ {
			off := (y*int(w) + x) * 4
			r, g, b := byte(14), byte(21), byte(17) // Deep Olive bg
			if y < 28 {
				r, g, b = 23, 31, 26 // Top macOS-style bar
			} else if x >= 90 && x <= 550 && y >= 70 && y <= 290 {
				r, g, b = 28, 38, 31 // Center window
				if y < 102 {
					r, g, b = 36, 48, 40 // Window titlebar
				}
				if x >= 110 && x <= 122 && y >= 80 && y <= 92 {
					r, g, b = 222, 138, 120 // Red dot
				} else if x >= 130 && x <= 142 && y >= 80 && y <= 92 {
					r, g, b = 225, 176, 82 // Gold dot
				} else if x >= 150 && x <= 162 && y >= 80 && y <= 92 {
					r, g, b = 116, 192, 124 // Green dot
				} else if x >= 120 && x <= 380 && y >= 130 && y <= 146 {
					r, g, b = 225, 176, 82 // Gold highlight line
				} else if x >= 120 && x <= 480 && (y >= 165 && y <= 173 || y >= 188 && y <= 196 || y >= 211 && y <= 219) {
					r, g, b = 174, 183, 166 // Text lines
				}
			}
			pixels[off] = r
			pixels[off+1] = g
			pixels[off+2] = b
			pixels[off+3] = 255
		}
	}

	var fb bytes.Buffer
	fb.Write([]byte{0, 0, 0, 1})
	_ = binary.Write(&fb, binary.BigEndian, uint16(0))
	_ = binary.Write(&fb, binary.BigEndian, uint16(0))
	_ = binary.Write(&fb, binary.BigEndian, w)
	_ = binary.Write(&fb, binary.BigEndian, h)
	_ = binary.Write(&fb, binary.BigEndian, int32(0))
	fb.Write(pixels)
	_, _ = conn.Write(fb.Bytes())

	// Keep connection open and drain incoming pointer/key events
	drain := make([]byte, 256)
	for {
		_ = conn.SetReadDeadline(time.Now().Add(60 * time.Second))
		if _, err := conn.Read(drain); err != nil {
			return
		}
	}
}

func runProxmox(addr string) {
	var mu sync.Mutex
	states := map[string]string{
		"101": "running",
		"102": "stopped",
		"201": "running",
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/api2/json/cluster/resources":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"data": []map[string]any{
					{"id": "node/pve-01", "type": "node", "node": "pve-01", "status": "online", "cpu": 0.18, "maxcpu": 16, "mem": 17179869184, "maxmem": 68719476736, "uptime": 891200},
					{"id": "qemu/101", "type": "qemu", "node": "pve-01", "vmid": 101, "name": "ubuntu-docker", "status": states["101"], "cpu": 0.11, "maxcpu": 4, "mem": 4294967296, "maxmem": 8589934592, "uptime": 420100},
					{"id": "qemu/102", "type": "qemu", "node": "pve-01", "vmid": 102, "name": "win11-workstation", "status": states["102"], "cpu": 0.00, "maxcpu": 8, "mem": 0, "maxmem": 17179869184, "uptime": 0},
					{"id": "lxc/201", "type": "lxc", "node": "pve-01", "vmid": 201, "name": "adguard-dns", "status": states["201"], "cpu": 0.02, "maxcpu": 2, "mem": 268435456, "maxmem": 1073741824, "uptime": 890000},
				},
			})
		case r.Method == http.MethodPost && strings.Contains(r.URL.Path, "/status/"):
			parts := strings.Split(strings.Trim(r.URL.Path, "/"), "/")
			if len(parts) >= 7 {
				vmid := parts[5]
				action := parts[7]
				switch action {
				case "start", "reboot":
					states[vmid] = "running"
				case "stop", "shutdown":
					states[vmid] = "stopped"
				}
			}
			_ = json.NewEncoder(w).Encode(map[string]any{"data": "UPID:pve-01:ok"})
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	})
	log.Printf("Dummy Proxmox VE API listening on %s", addr)
	log.Fatal(http.ListenAndServe(addr, mux))
}
