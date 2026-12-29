// Package dockerext implements the Docker & Compose Manager extension for
// NeoAccess. All Docker commands run over the authenticated user's own SSH
// host with strict container ID validation and allowlisted lifecycle actions.
package dockerext

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	sshproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/ssh"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

const ExtensionID = "docker-manager"

var (
	validContainerID = regexp.MustCompile(`^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}$`)
	allowedActions   = map[string]bool{
		"start":   true,
		"stop":    true,
		"restart": true,
		"pause":   true,
		"unpause": true,
	}
)

// Extension implements extensions.Extension for Docker & Compose management.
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
		Name:           "Docker & Compose Manager",
		Description:    "Adds native Docker protocol support to servers so you can inspect containers, Compose stacks, logs, and shells directly in Console tabs.",
		Category:       "integration",
		Version:        "1.0.0",
		Author:         "NeoLabs",
		Icon:           "docker",
		HasWorkspace:   false,
		DefaultEnabled: false,
		Capabilities:   []string{"docker.list", "docker.control", "docker.logs", "docker.compose"},
		ConfigSchema: []extensions.ConfigField{
			{
				Key:          "useSudo",
				Label:        "Run Docker with sudo",
				Description:  "Prefix docker commands with 'sudo -n' when the SSH user is not in the docker group.",
				Type:         "bool",
				DefaultValue: false,
			},
			{
				Key:          "logTailLines",
				Label:        "Default log tail lines",
				Description:  "Number of recent log lines loaded per container (20–2000).",
				Type:         "int",
				DefaultValue: 200,
			},
		},
	}
}

type containerItem struct {
	ID      string `json:"id"`
	Names   string `json:"names"`
	Image   string `json:"image"`
	State   string `json:"state"`
	Status  string `json:"status"`
	Ports   string `json:"ports"`
	Created string `json:"created"`
}

type composeProject struct {
	Name        string `json:"name"`
	Status      string `json:"status"`
	ConfigFiles string `json:"configFiles"`
}

func (e *Extension) RegisterRoutes(mux *http.ServeMux, authSvc *auth.Service, reg *extensions.Registry) {
	mux.HandleFunc("GET /api/extensions/docker-manager/{hostId}/overview", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		u, st, target, ok := e.resolveTarget(w, r, reg)
		if !ok {
			return
		}
		prefix := dockerPrefix(st.Config)
		ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
		defer cancel()

		psRes, err := e.sshGW.ExecHost(ctx, u.ID, target, prefix+` ps -a --format '{{json .}}'`)
		if err != nil {
			httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("SSH connection failed: %v", err), "SSH_DIAL_FAILED")
			return
		}
		if !psRes.OK {
			msg := strings.TrimSpace(psRes.Stderr)
			if msg == "" {
				msg = "Docker is not available or permission was denied on this host."
			}
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"available":  false,
				"error":      msg,
				"containers": []containerItem{},
				"projects":   []composeProject{},
			})
			return
		}

		containers := parseContainers(psRes.Stdout)

		// Best-effort Compose stack listing.
		var projects []composeProject
		compRes, compErr := e.sshGW.ExecHost(ctx, u.ID, target, prefix+` compose ls --all --format json`)
		if compErr == nil && compRes.OK {
			projects = parseComposeProjects(compRes.Stdout)
		}
		if projects == nil {
			projects = []composeProject{}
		}

		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"available":  true,
			"containers": containers,
			"projects":   projects,
		})
	}))

	mux.HandleFunc("POST /api/extensions/docker-manager/{hostId}/containers/{containerId}/{action}", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		u, st, target, ok := e.resolveTarget(w, r, reg)
		if !ok {
			return
		}
		cid := strings.TrimSpace(r.PathValue("containerId"))
		action := strings.ToLower(strings.TrimSpace(r.PathValue("action")))
		if !validContainerID.MatchString(cid) {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid container ID or name", "INVALID_CONTAINER")
			return
		}
		if !allowedActions[action] {
			httpx.ErrorCode(w, http.StatusBadRequest, "Unsupported container action", "INVALID_ACTION")
			return
		}
		ctx, cancel := context.WithTimeout(r.Context(), 25*time.Second)
		defer cancel()

		res, err := e.sshGW.ExecHost(ctx, u.ID, target, fmt.Sprintf("%s %s -- %s", dockerPrefix(st.Config), action, cid))
		if err != nil {
			httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("SSH connection failed: %v", err), "SSH_DIAL_FAILED")
			return
		}
		if !res.OK {
			httpx.ErrorCode(w, http.StatusBadGateway, strings.TrimSpace(res.Stderr), "DOCKER_ACTION_FAILED")
			return
		}
		httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true, "action": action, "containerId": cid})
	}))

	mux.HandleFunc("GET /api/extensions/docker-manager/{hostId}/containers/{containerId}/logs", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		u, st, target, ok := e.resolveTarget(w, r, reg)
		if !ok {
			return
		}
		cid := strings.TrimSpace(r.PathValue("containerId"))
		if !validContainerID.MatchString(cid) {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid container ID or name", "INVALID_CONTAINER")
			return
		}
		tail := defaultTail(st.Config)
		if raw := strings.TrimSpace(r.URL.Query().Get("tail")); raw != "" {
			if parsed, err := strconv.Atoi(raw); err == nil && parsed >= 10 && parsed <= 2000 {
				tail = parsed
			}
		}
		ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
		defer cancel()

		res, err := e.sshGW.ExecHost(ctx, u.ID, target, fmt.Sprintf("%s logs --tail %d --timestamps -- %s", dockerPrefix(st.Config), tail, cid))
		if err != nil {
			httpx.ErrorCode(w, http.StatusBadGateway, fmt.Sprintf("SSH connection failed: %v", err), "SSH_DIAL_FAILED")
			return
		}
		combined := res.Stdout
		if res.Stderr != "" {
			if combined != "" && !strings.HasSuffix(combined, "\n") {
				combined += "\n"
			}
			combined += res.Stderr
		}
		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"containerId": cid,
			"logs":        combined,
		})
	}))
}

func (e *Extension) resolveTarget(
	w http.ResponseWriter,
	r *http.Request,
	reg *extensions.Registry,
) (auth.User, extensions.State, hosts.ResolvedHost, bool) {
	u, _ := auth.UserFromContext(r.Context())
	st := reg.StateFor(r.Context(), u.ID, ExtensionID)
	if !st.Enabled {
		httpx.ErrorCode(w, http.StatusForbidden, "Docker & Compose Manager extension is disabled", "EXTENSION_DISABLED")
		return u, st, hosts.ResolvedHost{}, false
	}
	target, err := e.hosts.ResolveByID(r.Context(), u.ID, r.PathValue("hostId"))
	if err != nil {
		httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
		return u, st, hosts.ResolvedHost{}, false
	}
	if !target.HasProtocol(hosts.ProtoDocker) && !target.HasProtocol(hosts.ProtoSSH) && !target.HasProtocol(hosts.ProtoProxmox) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Docker Manager requires a Docker, SSH, or Proxmox host", "UNSUPPORTED_PROTOCOL")
		return u, st, hosts.ResolvedHost{}, false
	}
	return u, st, target, true
}

func dockerPrefix(cfg map[string]any) string {
	if v, ok := cfg["useSudo"].(bool); ok && v {
		return "sudo -n docker"
	}
	return "docker"
}

func defaultTail(cfg map[string]any) int {
	switch v := cfg["logTailLines"].(type) {
	case int:
		if v >= 20 && v <= 2000 {
			return v
		}
	case float64:
		n := int(v)
		if n >= 20 && n <= 2000 {
			return n
		}
	}
	return 200
}

func parseContainers(raw string) []containerItem {
	out := []containerItem{}
	for _, line := range strings.Split(raw, "\n") {
		trimmed := strings.TrimSpace(line)
		if trimmed == "" {
			continue
		}
		var m map[string]any
		if json.Unmarshal([]byte(trimmed), &m) != nil {
			continue
		}
		str := func(keys ...string) string {
			for _, k := range keys {
				if v, ok := m[k].(string); ok && v != "" {
					return v
				}
			}
			return ""
		}
		out = append(out, containerItem{
			ID:      str("ID", "id"),
			Names:   str("Names", "names"),
			Image:   str("Image", "image"),
			State:   strings.ToLower(str("State", "state")),
			Status:  str("Status", "status"),
			Ports:   str("Ports", "ports"),
			Created: str("RunningFor", "CreatedAt", "created"),
		})
	}
	return out
}

func parseComposeProjects(raw string) []composeProject {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	var items []map[string]any
	if json.Unmarshal([]byte(trimmed), &items) != nil {
		return nil
	}
	out := make([]composeProject, 0, len(items))
	for _, m := range items {
		str := func(keys ...string) string {
			for _, k := range keys {
				if v, ok := m[k].(string); ok && v != "" {
					return v
				}
			}
			return ""
		}
		out = append(out, composeProject{
			Name:        str("Name", "name"),
			Status:      str("Status", "status"),
			ConfigFiles: str("ConfigFiles", "configFiles"),
		})
	}
	return out
}
