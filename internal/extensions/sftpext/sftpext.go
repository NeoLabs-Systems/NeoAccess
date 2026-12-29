// Package sftpext implements the SFTP File Manager extension for NeoAccess.
// All operations are strictly scoped to the authenticated user's own hosts and
// gated on the user's extension enablement state.
package sftpext

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"path"
	"sort"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	sshproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/ssh"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/pkg/sftp"
	"golang.org/x/crypto/ssh"
)

const (
	ExtensionID    = "sftp-manager"
	maxUploadBytes = 8 << 20 // 8 MB per upload
)

// Extension implements extensions.Extension for SFTP file management.
type Extension struct {
	extensions.BaseExtension
	hosts *hosts.Service
	sshGW *sshproto.Gateway
}

func New(hostsSvc *hosts.Service, sshGW *sshproto.Gateway) *Extension {
	return &Extension{hosts: hostsSvc, sshGW: sshGW}
}

func (e *Extension) Manifest() extensions.Manifest {
	return extensions.Manifest{
		ID:             ExtensionID,
		Name:           "SFTP File Manager",
		Description:    "Adds native SFTP protocol support to servers so you can browse directories, edit files inline, and transfer data directly from Console tabs.",
		Category:       "integration",
		Version:        "1.0.0",
		Author:         "NeoLabs",
		Icon:           "folder",
		HasWorkspace:   false,
		DefaultEnabled: false,
		Capabilities:   []string{"sftp.browse", "sftp.edit", "sftp.transfer"},
		ConfigSchema: []extensions.ConfigField{
			{
				Key:          "showHidden",
				Label:        "Show hidden files by default",
				Description:  "Include dotfiles (names starting with '.') when listing directories.",
				Type:         "bool",
				DefaultValue: false,
			},
			{
				Key:          "maxEditSizeKB",
				Label:        "Inline editor max file size (KB)",
				Description:  "Maximum text file size allowed in the inline editor (64–4096 KB).",
				Type:         "int",
				DefaultValue: 512,
			},
		},
	}
}

type fileEntry struct {
	Name    string `json:"name"`
	Path    string `json:"path"`
	IsDir   bool   `json:"isDir"`
	Size    int64  `json:"size"`
	Mode    string `json:"mode"`
	ModTime string `json:"modTime"`
}

func (e *Extension) RegisterRoutes(mux *http.ServeMux, authSvc *auth.Service, reg *extensions.Registry) {
	mux.HandleFunc("GET /api/extensions/sftp-manager/{hostId}/list", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		e.withSFTP(w, r, reg, func(st extensions.State, client *sftp.Client) {
			reqPath := strings.TrimSpace(r.URL.Query().Get("path"))
			if reqPath == "" || reqPath == "~" {
				if wd, err := client.Getwd(); err == nil && wd != "" {
					reqPath = wd
				} else {
					reqPath = "/"
				}
			}
			cleanPath := path.Clean("/" + strings.TrimPrefix(reqPath, "/"))
			infos, err := client.ReadDir(cleanPath)
			if err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to list %s: %v", cleanPath, err), "SFTP_ERROR")
				return
			}
			showHidden := r.URL.Query().Get("hidden") == "1"
			if r.URL.Query().Get("hidden") == "" {
				if v, ok := st.Config["showHidden"].(bool); ok {
					showHidden = v
				}
			}
			entries := make([]fileEntry, 0, len(infos))
			for _, info := range infos {
				name := info.Name()
				if !showHidden && strings.HasPrefix(name, ".") {
					continue
				}
				entries = append(entries, fileEntry{
					Name:    name,
					Path:    path.Join(cleanPath, name),
					IsDir:   info.IsDir(),
					Size:    info.Size(),
					Mode:    info.Mode().String(),
					ModTime: info.ModTime().UTC().Format(time.RFC3339),
				})
			}
			sort.Slice(entries, func(i, j int) bool {
				if entries[i].IsDir != entries[j].IsDir {
					return entries[i].IsDir
				}
				return strings.ToLower(entries[i].Name) < strings.ToLower(entries[j].Name)
			})
			parent := path.Dir(cleanPath)
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"path":    cleanPath,
				"parent":  parent,
				"entries": entries,
			})
		})
	}))

	mux.HandleFunc("GET /api/extensions/sftp-manager/{hostId}/read", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		e.withSFTP(w, r, reg, func(st extensions.State, client *sftp.Client) {
			targetPath := cleanRemotePath(r.URL.Query().Get("path"))
			if targetPath == "" || targetPath == "/" {
				httpx.ErrorCode(w, http.StatusBadRequest, "Valid file path is required", "INVALID_PATH")
				return
			}
			maxKB := intConfig(st.Config, "maxEditSizeKB", 512, 64, 4096)
			info, err := client.Stat(targetPath)
			if err != nil {
				httpx.ErrorCode(w, http.StatusNotFound, fmt.Sprintf("File not found: %v", err), "NOT_FOUND")
				return
			}
			if info.IsDir() {
				httpx.ErrorCode(w, http.StatusBadRequest, "Cannot open a directory in the text editor", "IS_DIRECTORY")
				return
			}
			if info.Size() > int64(maxKB)*1024 {
				httpx.ErrorCode(w, http.StatusRequestEntityTooLarge, fmt.Sprintf("File exceeds inline editor limit (%d KB)", maxKB), "FILE_TOO_LARGE")
				return
			}
			f, err := client.Open(targetPath)
			if err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to open file: %v", err), "SFTP_ERROR")
				return
			}
			defer f.Close()
			raw, err := io.ReadAll(io.LimitReader(f, int64(maxKB)*1024+1))
			if err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to read file: %v", err), "SFTP_ERROR")
				return
			}
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"path":    targetPath,
				"size":    len(raw),
				"content": string(raw),
			})
		})
	}))

	mux.HandleFunc("PUT /api/extensions/sftp-manager/{hostId}/write", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Path    string `json:"path"`
			Content string `json:"content"`
		}
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
			return
		}
		targetPath := cleanRemotePath(body.Path)
		if targetPath == "" || targetPath == "/" {
			httpx.ErrorCode(w, http.StatusBadRequest, "Valid file path is required", "INVALID_PATH")
			return
		}
		e.withSFTP(w, r, reg, func(st extensions.State, client *sftp.Client) {
			f, err := client.Create(targetPath)
			if err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to open file for writing: %v", err), "SFTP_ERROR")
				return
			}
			defer f.Close()
			n, err := f.Write([]byte(body.Content))
			if err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to write file: %v", err), "SFTP_ERROR")
				return
			}
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"ok":    true,
				"path":  targetPath,
				"bytes": n,
			})
		})
	}))

	mux.HandleFunc("GET /api/extensions/sftp-manager/{hostId}/download", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		targetPath := cleanRemotePath(r.URL.Query().Get("path"))
		if targetPath == "" || targetPath == "/" {
			httpx.ErrorCode(w, http.StatusBadRequest, "Valid file path is required", "INVALID_PATH")
			return
		}
		e.withSFTP(w, r, reg, func(_ extensions.State, client *sftp.Client) {
			f, err := client.Open(targetPath)
			if err != nil {
				httpx.ErrorCode(w, http.StatusNotFound, fmt.Sprintf("File not found: %v", err), "NOT_FOUND")
				return
			}
			defer f.Close()
			name := path.Base(targetPath)
			w.Header().Set("Content-Type", "application/octet-stream")
			w.Header().Set("Content-Disposition", fmt.Sprintf(`attachment; filename="%s"`, strings.ReplaceAll(name, `"`, "")))
			_, _ = io.Copy(w, f)
		})
	}))

	mux.HandleFunc("POST /api/extensions/sftp-manager/{hostId}/upload", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Path          string `json:"path"`
			ContentBase64 string `json:"contentBase64"`
		}
		if err := json.NewDecoder(io.LimitReader(r.Body, maxUploadBytes*2)).Decode(&body); err != nil {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
			return
		}
		targetPath := cleanRemotePath(body.Path)
		if targetPath == "" || targetPath == "/" {
			httpx.ErrorCode(w, http.StatusBadRequest, "Valid destination path is required", "INVALID_PATH")
			return
		}
		raw, err := base64.StdEncoding.DecodeString(body.ContentBase64)
		if err != nil {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid base64 payload", "INVALID_PAYLOAD")
			return
		}
		if len(raw) > maxUploadBytes {
			httpx.ErrorCode(w, http.StatusRequestEntityTooLarge, "Upload exceeds 8 MB limit", "FILE_TOO_LARGE")
			return
		}
		e.withSFTP(w, r, reg, func(_ extensions.State, client *sftp.Client) {
			f, err := client.Create(targetPath)
			if err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to create remote file: %v", err), "SFTP_ERROR")
				return
			}
			defer f.Close()
			n, err := f.Write(raw)
			if err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to write uploaded file: %v", err), "SFTP_ERROR")
				return
			}
			httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true, "path": targetPath, "bytes": n})
		})
	}))

	mux.HandleFunc("POST /api/extensions/sftp-manager/{hostId}/mkdir", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Path string `json:"path"`
		}
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
			return
		}
		targetPath := cleanRemotePath(body.Path)
		if targetPath == "" || targetPath == "/" {
			httpx.ErrorCode(w, http.StatusBadRequest, "Valid directory path is required", "INVALID_PATH")
			return
		}
		e.withSFTP(w, r, reg, func(_ extensions.State, client *sftp.Client) {
			if err := client.MkdirAll(targetPath); err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to create folder: %v", err), "SFTP_ERROR")
				return
			}
			httpx.WriteJSON(w, http.StatusCreated, map[string]any{"ok": true, "path": targetPath})
		})
	}))

	mux.HandleFunc("DELETE /api/extensions/sftp-manager/{hostId}/delete", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		targetPath := cleanRemotePath(r.URL.Query().Get("path"))
		if targetPath == "" || targetPath == "/" {
			httpx.ErrorCode(w, http.StatusBadRequest, "Cannot delete root directory", "INVALID_PATH")
			return
		}
		e.withSFTP(w, r, reg, func(_ extensions.State, client *sftp.Client) {
			if err := client.RemoveAll(targetPath); err != nil {
				httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("Failed to delete %s: %v", targetPath, err), "SFTP_ERROR")
				return
			}
			httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true})
		})
	}))
}

func (e *Extension) withSFTP(
	w http.ResponseWriter,
	r *http.Request,
	reg *extensions.Registry,
	fn func(st extensions.State, client *sftp.Client),
) {
	u, _ := auth.UserFromContext(r.Context())
	st := reg.StateFor(r.Context(), u.ID, ExtensionID)
	if !st.Enabled {
		httpx.ErrorCode(w, http.StatusForbidden, "SFTP File Manager extension is disabled", "EXTENSION_DISABLED")
		return
	}
	target, err := e.hosts.ResolveByID(r.Context(), u.ID, r.PathValue("hostId"))
	if err != nil {
		httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
		return
	}
	if !target.HasProtocol(hosts.ProtoSFTP) && !target.HasProtocol(hosts.ProtoSSH) && !target.HasProtocol(hosts.ProtoProxmox) {
		httpx.ErrorCode(w, http.StatusBadRequest, "SFTP requires an SFTP, SSH, or Proxmox host", "UNSUPPORTED_PROTOCOL")
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()

	sshClient, _, err := e.sshGW.DialHost(ctx, u.ID, target)
	if err != nil {
		httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("SSH connection failed: %v", err), "SSH_DIAL_FAILED")
		return
	}
	defer sshClient.Close()

	sftpClient, err := newSFTPClient(sshClient)
	if err != nil {
		httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("SFTP subsystem unavailable on host: %v", err), "SFTP_UNAVAILABLE")
		return
	}
	defer sftpClient.Close()

	fn(st, sftpClient)
}

func newSFTPClient(sshClient *ssh.Client) (*sftp.Client, error) {
	return sftp.NewClient(sshClient)
}

func cleanRemotePath(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return ""
	}
	return path.Clean("/" + strings.TrimPrefix(trimmed, "/"))
}

func intConfig(cfg map[string]any, key string, fallback, minVal, maxVal int) int {
	v, ok := cfg[key]
	if !ok {
		return fallback
	}
	var n int
	switch t := v.(type) {
	case int:
		n = t
	case float64:
		n = int(t)
	default:
		return fallback
	}
	if n < minVal {
		return minVal
	}
	if n > maxVal {
		return maxVal
	}
	return n
}
