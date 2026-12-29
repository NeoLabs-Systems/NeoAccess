// Package broadcast implements the Multi-Server Broadcast Command Runner
// extension for NeoAccess. Commands are fanned out concurrently with a bounded
// semaphore and strict per-user host resolution.
package broadcast

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	sshproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/ssh"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

const (
	ExtensionID      = "broadcast-runner"
	maxTargetsPerRun = 50
)

// Extension implements extensions.Extension for multi-server command broadcasts.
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
		Name:           "Broadcast Runner",
		Description:    "Execute a command or saved snippet across multiple SSH servers or entire folders in parallel with per-host output.",
		Category:       "automation",
		Version:        "1.0.0",
		Author:         "NeoLabs",
		Icon:           "broadcast",
		HasWorkspace:   true,
		WorkspaceLabel: "Broadcast",
		WorkspaceIcon:  "broadcast",
		DefaultEnabled: false,
		Capabilities:   []string{"broadcast.exec"},
		ConfigSchema: []extensions.ConfigField{
			{
				Key:          "maxConcurrency",
				Label:        "Max parallel servers",
				Description:  "Maximum number of SSH hosts executed concurrently (1–20).",
				Type:         "int",
				DefaultValue: 6,
			},
			{
				Key:          "timeoutSeconds",
				Label:        "Per-host timeout (seconds)",
				Description:  "Abort slow commands after this many seconds (5–300).",
				Type:         "int",
				DefaultValue: 30,
			},
		},
	}
}

type hostRunResult struct {
	HostID     string `json:"hostId"`
	HostName   string `json:"hostName"`
	OK         bool   `json:"ok"`
	ExitCode   int    `json:"exitCode"`
	Stdout     string `json:"stdout"`
	Stderr     string `json:"stderr"`
	DurationMs int64  `json:"durationMs"`
}

func (e *Extension) RegisterRoutes(mux *http.ServeMux, authSvc *auth.Service, reg *extensions.Registry) {
	mux.HandleFunc("POST /api/extensions/broadcast-runner/run", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		u, _ := auth.UserFromContext(r.Context())
		st := reg.StateFor(r.Context(), u.ID, ExtensionID)
		if !st.Enabled {
			httpx.ErrorCode(w, http.StatusForbidden, "Broadcast Runner extension is disabled", "EXTENSION_DISABLED")
			return
		}
		var body struct {
			HostIDs []string `json:"hostIds"`
			Command string   `json:"command"`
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
		if len(body.HostIDs) == 0 {
			httpx.ErrorCode(w, http.StatusBadRequest, "Select at least one target server", "NO_TARGETS")
			return
		}

		// Deduplicate and strictly resolve each host under u.ID for complete user isolation.
		seen := make(map[string]bool, len(body.HostIDs))
		targets := make([]hosts.ResolvedHost, 0, len(body.HostIDs))
		for _, rawID := range body.HostIDs {
			id := strings.TrimSpace(rawID)
			if id == "" || seen[id] {
				continue
			}
			seen[id] = true
			if len(targets) >= maxTargetsPerRun {
				break
			}
			h, err := e.hosts.ResolveByID(r.Context(), u.ID, id)
			if err != nil {
				continue
			}
			if !h.HasProtocol(hosts.ProtoSSH) && !h.HasProtocol(hosts.ProtoProxmox) {
				continue
			}
			targets = append(targets, h)
		}
		if len(targets) == 0 {
			httpx.ErrorCode(w, http.StatusBadRequest, "No eligible SSH/Proxmox servers found for your account", "NO_ELIGIBLE_TARGETS")
			return
		}

		concurrency := intCfg(st.Config, "maxConcurrency", 6, 1, 20)
		timeoutSec := intCfg(st.Config, "timeoutSeconds", 30, 5, 300)

		results := make([]hostRunResult, len(targets))
		sem := make(chan struct{}, concurrency)
		var wg sync.WaitGroup

		for i, h := range targets {
			wg.Add(1)
			go func(idx int, target hosts.ResolvedHost) {
				defer wg.Done()
				sem <- struct{}{}
				defer func() { <-sem }()

				execCtx, cancel := context.WithTimeout(r.Context(), time.Duration(timeoutSec)*time.Second)
				defer cancel()

				res, _ := e.sshGW.ExecHost(execCtx, u.ID, target, cmd)
				results[idx] = hostRunResult{
					HostID:     target.ID,
					HostName:   target.Name,
					OK:         res.OK,
					ExitCode:   res.ExitCode,
					Stdout:     res.Stdout,
					Stderr:     res.Stderr,
					DurationMs: res.DurationMs,
				}
			}(i, h)
		}
		wg.Wait()

		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"command": cmd,
			"results": results,
		})
	}))
}

func intCfg(cfg map[string]any, key string, fallback, minVal, maxVal int) int {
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
