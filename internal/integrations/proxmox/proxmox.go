package proxmox

import (
	"context"
	"crypto/tls"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

// Resource represents a Proxmox VE cluster node, QEMU VM, or LXC container.
type Resource struct {
	ID      string  `json:"id"`
	Type    string  `json:"type"` // node | qemu | lxc
	Node    string  `json:"node"`
	VMID    int     `json:"vmid,omitempty"`
	Name    string  `json:"name"`
	Status  string  `json:"status"`
	CPU     float64 `json:"cpu"`
	MaxCPU  int     `json:"maxcpu"`
	Mem     int64   `json:"mem"`
	MaxMem  int64   `json:"maxmem"`
	Uptime  int64   `json:"uptime"`
}

// Service bridges NeoAccess to Proxmox VE clusters via REST API.
type Service struct {
	hosts *hosts.Service
}

// New creates a Proxmox integration Service.
func New(hostsSvc *hosts.Service) *Service {
	return &Service{hosts: hostsSvc}
}

// Register mounts Proxmox endpoints on mux.
func (s *Service) Register(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /api/proxmox/{hostId}/resources", authSvc.RequireAuth(s.handleResources))
	mux.HandleFunc("POST /api/proxmox/{hostId}/nodes/{node}/{kind}/{vmid}/action", authSvc.RequireAuth(s.handleAction))
}

func (s *Service) handleResources(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	target, err := s.hosts.ResolveByID(r.Context(), u.ID, r.PathValue("hostId"))
	if err != nil {
		httpx.ErrorCode(w, http.StatusNotFound, "Proxmox host not found", "NOT_FOUND")
		return
	}
	if target.Protocol != hosts.ProtoProxmox {
		httpx.ErrorCode(w, http.StatusBadRequest, "Host is not a Proxmox VE integration", "BAD_REQUEST")
		return
	}

	client, baseURL, authHeader, csrfToken, err := s.prepareClient(r.Context(), target)
	if err != nil {
		httpx.Error(w, http.StatusBadGateway, err.Error())
		return
	}
	_ = csrfToken

	req, err := http.NewRequestWithContext(r.Context(), http.MethodGet, baseURL+"/api2/json/cluster/resources", nil)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, err.Error())
		return
	}
	applyAuthHeader(req, authHeader)

	resp, err := client.Do(req)
	if err != nil {
		httpx.Error(w, http.StatusBadGateway, fmt.Sprintf("Proxmox API unreachable: %v", err))
		return
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 4<<20))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		httpx.Error(w, http.StatusBadGateway, fmt.Sprintf("Proxmox API returned %d: %s", resp.StatusCode, strings.TrimSpace(string(body))))
		return
	}

	var envelope struct {
		Data []Resource `json:"data"`
	}
	if err := json.Unmarshal(body, &envelope); err != nil {
		httpx.Error(w, http.StatusBadGateway, "Invalid Proxmox JSON response")
		return
	}

	filtered := make([]Resource, 0, len(envelope.Data))
	for _, res := range envelope.Data {
		if res.Type == "node" || res.Type == "qemu" || res.Type == "lxc" {
			if res.Name == "" {
				res.Name = res.Node
			}
			filtered = append(filtered, res)
		}
	}

	s.hosts.RecordConnected(context.Background(), u.ID, target.ID, "")
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"resources": filtered})
}

func (s *Service) handleAction(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	target, err := s.hosts.ResolveByID(r.Context(), u.ID, r.PathValue("hostId"))
	if err != nil {
		httpx.ErrorCode(w, http.StatusNotFound, "Proxmox host not found", "NOT_FOUND")
		return
	}
	node := r.PathValue("node")
	kind := r.PathValue("kind")
	vmid := r.PathValue("vmid")
	if kind != "qemu" && kind != "lxc" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Kind must be qemu or lxc", "BAD_REQUEST")
		return
	}

	var body struct {
		Action string `json:"action"` // start | stop | shutdown | reboot | reset
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	action := strings.ToLower(strings.TrimSpace(body.Action))
	switch action {
	case "start", "stop", "shutdown", "reboot", "reset":
	default:
		httpx.ErrorCode(w, http.StatusBadRequest, "Unsupported power action", "INVALID_ACTION")
		return
	}

	client, baseURL, authHeader, csrfToken, err := s.prepareClient(r.Context(), target)
	if err != nil {
		httpx.Error(w, http.StatusBadGateway, err.Error())
		return
	}

	endpoint := fmt.Sprintf("%s/api2/json/nodes/%s/%s/%s/status/%s", baseURL, url.PathEscape(node), kind, url.PathEscape(vmid), action)
	req, err := http.NewRequestWithContext(r.Context(), http.MethodPost, endpoint, nil)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, err.Error())
		return
	}
	applyAuthHeader(req, authHeader)
	if csrfToken != "" {
		req.Header.Set("CSRFPreventionToken", csrfToken)
	}

	resp, err := client.Do(req)
	if err != nil {
		httpx.Error(w, http.StatusBadGateway, fmt.Sprintf("Proxmox action failed: %v", err))
		return
	}
	defer resp.Body.Close()
	respBody, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		httpx.Error(w, http.StatusBadGateway, fmt.Sprintf("Proxmox returned %d: %s", resp.StatusCode, strings.TrimSpace(string(respBody))))
		return
	}

	httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true, "action": action})
}

func (s *Service) prepareClient(ctx context.Context, target hosts.ResolvedHost) (client *http.Client, baseURL, authHeader, csrfToken string, err error) {
	tlsVerify := true
	if v, ok := target.Config["tlsVerify"].(bool); ok {
		tlsVerify = v
	}
	scheme := "https"
	if v, ok := target.Config["scheme"].(string); ok && (v == "http" || v == "https") {
		scheme = v
	}
	baseURL = fmt.Sprintf("%s://%s:%d", scheme, target.Hostname, target.Port)
	client = &http.Client{
		Timeout: 10 * time.Second,
		Transport: &http.Transport{
			TLSClientConfig: &tls.Config{InsecureSkipVerify: !tlsVerify},
		},
	}

	if target.AuthType == hosts.AuthAPIToken {
		tokenID := strings.TrimSpace(target.Username)
		secret := strings.TrimSpace(target.AuthSecret)
		if tokenID == "" || secret == "" {
			return nil, "", "", "", fmt.Errorf("Proxmox API-Token ID und Secret erforderlich")
		}
		return client, baseURL, fmt.Sprintf("PVEAPIToken=%s=%s", tokenID, secret), "", nil
	}

	// Password auth -> acquire Proxmox ticket
	form := url.Values{}
	user := strings.TrimSpace(target.Username)
	if !strings.Contains(user, "@") {
		realm, _ := target.Config["proxmoxRealm"].(string)
		if realm == "" {
			realm = "pam"
		}
		user = user + "@" + realm
	}
	form.Set("username", user)
	form.Set("password", target.AuthSecret)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, baseURL+"/api2/json/access/ticket", strings.NewReader(form.Encode()))
	if err != nil {
		return nil, "", "", "", err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := client.Do(req)
	if err != nil {
		return nil, "", "", "", fmt.Errorf("Proxmox Login fehlgeschlagen: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil, "", "", "", fmt.Errorf("Proxmox Login abgelehnt (%d)", resp.StatusCode)
	}
	var ticketResp struct {
		Data struct {
			Ticket string `json:"ticket"`
			CSRF   string `json:"CSRFPreventionToken"`
		} `json:"data"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&ticketResp); err != nil || ticketResp.Data.Ticket == "" {
		return nil, "", "", "", fmt.Errorf("Ungültige Proxmox Ticket-Antwort")
	}
	return client, baseURL, "COOKIE:" + ticketResp.Data.Ticket, ticketResp.Data.CSRF, nil
}

func applyAuthHeader(req *http.Request, authHeader string) {
	if strings.HasPrefix(authHeader, "COOKIE:") {
		req.Header.Set("Cookie", "PVEAuthCookie="+strings.TrimPrefix(authHeader, "COOKIE:"))
	} else if authHeader != "" {
		req.Header.Set("Authorization", authHeader)
	}
}
