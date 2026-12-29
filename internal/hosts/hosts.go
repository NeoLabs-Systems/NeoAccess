package hosts

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/secretbox"
	"github.com/google/uuid"
)

const (
	CategoryRemote   = "remote"   // Direct remote access protocols (SSH, VNC, ARD)
	CategoryPlatform = "platform" // Platforms & hardware integrations (Proxmox, JetKVM)

	ProtoSSH     = "ssh"
	ProtoSFTP    = "sftp"
	ProtoVNC     = "vnc"
	ProtoARD     = "ard"
	ProtoProxmox = "proxmox"
	ProtoDocker  = "docker"
	ProtoJetKVM  = "jetkvm"

	AuthPassword = "password"
	AuthSSHKey   = "ssh_key"
	AuthAPIToken = "api_token"
	AuthNone     = "none"
)

// Group organizes hosts in the Servers tab.
type Group struct {
	ID        string `json:"id"`
	Name      string `json:"name"`
	Icon      string `json:"icon"`
	SortOrder int    `json:"sortOrder"`
	CreatedAt string `json:"createdAt"`
}

// Host represents a remote target or infrastructure platform.
// Secrets are never returned in API responses; only HasAuthSecret / HasAuthPassphrase flags.
type Host struct {
	ID                 string         `json:"id"`
	GroupID            *string        `json:"groupId,omitempty"`
	Category           string         `json:"category"`
	Name               string         `json:"name"`
	Hostname           string         `json:"hostname"`
	Port               int            `json:"port"`
	Protocol           string         `json:"protocol"`
	Username           string         `json:"username"`
	AuthType           string         `json:"authType"`
	HasAuthSecret      bool           `json:"hasAuthSecret"`
	HasAuthPassphrase  bool           `json:"hasAuthPassphrase"`
	CredentialID       *string        `json:"credentialId,omitempty"`
	Config             map[string]any `json:"config"`
	Tags               []string       `json:"tags"`
	Notes              string         `json:"notes"`
	HostKeyFingerprint string         `json:"hostKeyFingerprint,omitempty"`
	LastConnectedAt    *string        `json:"lastConnectedAt,omitempty"`
	CreatedAt          string         `json:"createdAt"`
	UpdatedAt          string         `json:"updatedAt"`
}

// HasProtocol reports whether the host supports proto (either as its primary
// protocol or in its multi-protocol config["protocols"] list).
func (h Host) HasProtocol(proto string) bool {
	if h.Protocol == proto {
		return true
	}
	if h.Config == nil {
		return false
	}
	raw, ok := h.Config["protocols"]
	if !ok {
		return false
	}
	switch list := raw.(type) {
	case []any:
		for _, item := range list {
			if s, ok := item.(string); ok && strings.EqualFold(strings.TrimSpace(s), proto) {
				return true
			}
		}
	case []string:
		for _, s := range list {
			if strings.EqualFold(strings.TrimSpace(s), proto) {
				return true
			}
		}
	}
	return false
}

// ProtocolPort resolves the port for a specific protocol on a multi-protocol host.
func (h Host) ProtocolPort(proto string, fallback int) int {
	if h.Config != nil {
		key := proto + "Port"
		if proto == ProtoARD {
			if p := intFromConfig(h.Config, "vncPort"); p > 0 {
				return p
			}
		}
		if p := intFromConfig(h.Config, key); p > 0 {
			return p
		}
	}
	if h.Protocol == proto && h.Port > 0 && h.Port <= 65535 {
		return h.Port
	}
	return fallback
}

func intFromConfig(cfg map[string]any, key string) int {
	switch v := cfg[key].(type) {
	case float64:
		if int(v) > 0 && int(v) <= 65535 {
			return int(v)
		}
	case int:
		if v > 0 && v <= 65535 {
			return v
		}
	case string:
		if n, err := strconv.Atoi(strings.TrimSpace(v)); err == nil && n > 0 && n <= 65535 {
			return n
		}
	}
	return 0
}

// ResolvedHost includes decrypted inline auth material for server-side protocol adapters.
type ResolvedHost struct {
	Host
	AuthSecret     string
	AuthPassphrase string
}

// Service manages hosts and groups.
type Service struct {
	db  *dbx.DB
	box *secretbox.Box
}

// New creates a hosts Service.
func New(db *dbx.DB, box *secretbox.Box) *Service {
	return &Service{db: db, box: box}
}

// Register mounts host and group routes on mux.
func (s *Service) Register(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /api/hosts", authSvc.RequireAuth(s.handleListHosts))
	mux.HandleFunc("POST /api/hosts", authSvc.RequireAuth(s.handleCreateHost))
	mux.HandleFunc("POST /api/hosts/test", authSvc.RequireAuth(s.handleTestRaw))
	mux.HandleFunc("PUT /api/hosts/{id}", authSvc.RequireAuth(s.handleUpdateHost))
	mux.HandleFunc("DELETE /api/hosts/{id}", authSvc.RequireAuth(s.handleDeleteHost))
	mux.HandleFunc("POST /api/hosts/{id}/test", authSvc.RequireAuth(s.handleTestHost))

	mux.HandleFunc("GET /api/groups", authSvc.RequireAuth(s.handleListGroups))
	mux.HandleFunc("POST /api/groups", authSvc.RequireAuth(s.handleCreateGroup))
	mux.HandleFunc("PUT /api/groups/{id}", authSvc.RequireAuth(s.handleUpdateGroup))
	mux.HandleFunc("DELETE /api/groups/{id}", authSvc.RequireAuth(s.handleDeleteGroup))
}

// GetByID loads a single sanitized host owned by userID.
func (s *Service) GetByID(ctx context.Context, userID int64, id string) (Host, error) {
	rh, err := s.ResolveByID(ctx, userID, id)
	if err != nil {
		return Host{}, err
	}
	return rh.Host, nil
}

// ResolveByID loads a host owned by userID and decrypts its inline auth secret.
func (s *Service) ResolveByID(ctx context.Context, userID int64, id string) (ResolvedHost, error) {
	var rh ResolvedHost
	var groupID, credID, lastConn sql.NullString
	var tagsJSON, configJSON, secEnc, passEnc string
	err := s.db.R.QueryRowContext(ctx,
		`SELECT id, group_id, category, name, hostname, port, protocol, username,
		        auth_type, auth_secret_enc, auth_passphrase_enc, credential_id,
		        config_json, tags_json, notes, host_key_fingerprint, last_connected_at,
		        created_at, updated_at
		 FROM hosts WHERE id = ? AND user_id = ?`,
		id, userID,
	).Scan(
		&rh.ID, &groupID, &rh.Category, &rh.Name, &rh.Hostname, &rh.Port, &rh.Protocol, &rh.Username,
		&rh.AuthType, &secEnc, &passEnc, &credID,
		&configJSON, &tagsJSON, &rh.Notes, &rh.HostKeyFingerprint, &lastConn,
		&rh.CreatedAt, &rh.UpdatedAt,
	)
	if err != nil {
		return ResolvedHost{}, err
	}
	if groupID.Valid && groupID.String != "" {
		v := groupID.String
		rh.GroupID = &v
	}
	if credID.Valid && credID.String != "" {
		v := credID.String
		rh.CredentialID = &v
	}
	if lastConn.Valid && lastConn.String != "" {
		v := lastConn.String
		rh.LastConnectedAt = &v
	}
	_ = json.Unmarshal([]byte(tagsJSON), &rh.Tags)
	if rh.Tags == nil {
		rh.Tags = []string{}
	}
	_ = json.Unmarshal([]byte(configJSON), &rh.Config)
	if rh.Config == nil {
		rh.Config = map[string]any{}
	}
	if secEnc != "" {
		rh.HasAuthSecret = true
		if s.box != nil {
			rh.AuthSecret, err = s.box.Open(secEnc)
			if err != nil {
				return ResolvedHost{}, fmt.Errorf("hosts: decrypt auth secret: %w", err)
			}
		}
	}
	if passEnc != "" {
		rh.HasAuthPassphrase = true
		if s.box != nil {
			rh.AuthPassphrase, err = s.box.Open(passEnc)
			if err != nil {
				return ResolvedHost{}, fmt.Errorf("hosts: decrypt auth passphrase: %w", err)
			}
		}
	}
	return rh, nil
}

// RecordConnected updates last_connected_at and optionally stores a TOFU host key fingerprint.
func (s *Service) RecordConnected(ctx context.Context, userID int64, hostID, fingerprint string) {
	if fingerprint != "" {
		_, _ = s.db.W.ExecContext(ctx,
			`UPDATE hosts
			 SET last_connected_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now'),
			     host_key_fingerprint = CASE WHEN host_key_fingerprint = '' THEN ? ELSE host_key_fingerprint END
			 WHERE id = ? AND user_id = ?`,
			fingerprint, hostID, userID,
		)
		return
	}
	_, _ = s.db.W.ExecContext(ctx,
		`UPDATE hosts SET last_connected_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now') WHERE id = ? AND user_id = ?`,
		hostID, userID,
	)
}

func (s *Service) handleListHosts(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT id, group_id, category, name, hostname, port, protocol, username,
		        auth_type, auth_secret_enc != '', auth_passphrase_enc != '', credential_id,
		        config_json, tags_json, notes, host_key_fingerprint, last_connected_at,
		        created_at, updated_at
		 FROM hosts WHERE user_id = ? ORDER BY lower(name) ASC`,
		u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load hosts")
		return
	}
	defer rows.Close()

	items := make([]Host, 0)
	for rows.Next() {
		var h Host
		var groupID, credID, lastConn sql.NullString
		var tagsJSON, configJSON string
		if err := rows.Scan(
			&h.ID, &groupID, &h.Category, &h.Name, &h.Hostname, &h.Port, &h.Protocol, &h.Username,
			&h.AuthType, &h.HasAuthSecret, &h.HasAuthPassphrase, &credID,
			&configJSON, &tagsJSON, &h.Notes, &h.HostKeyFingerprint, &lastConn,
			&h.CreatedAt, &h.UpdatedAt,
		); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode hosts")
			return
		}
		if groupID.Valid && groupID.String != "" {
			v := groupID.String
			h.GroupID = &v
		}
		if credID.Valid && credID.String != "" {
			v := credID.String
			h.CredentialID = &v
		}
		if lastConn.Valid && lastConn.String != "" {
			v := lastConn.String
			h.LastConnectedAt = &v
		}
		_ = json.Unmarshal([]byte(tagsJSON), &h.Tags)
		if h.Tags == nil {
			h.Tags = []string{}
		}
		_ = json.Unmarshal([]byte(configJSON), &h.Config)
		if h.Config == nil {
			h.Config = map[string]any{}
		}
		items = append(items, h)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"hosts": items})
}

type hostPayload struct {
	GroupID        *string        `json:"groupId"`
	Category       string         `json:"category"`
	Name           string         `json:"name"`
	Hostname       string         `json:"hostname"`
	Port           int            `json:"port"`
	Protocol       string         `json:"protocol"`
	Username       string         `json:"username"`
	AuthType       string         `json:"authType"`
	AuthSecret     *string        `json:"authSecret"`
	AuthPassphrase *string        `json:"authPassphrase"`
	CredentialID   *string        `json:"credentialId"`
	Config         map[string]any `json:"config"`
	Tags           []string       `json:"tags"`
	Notes          string         `json:"notes"`
}

func (s *Service) handleCreateHost(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	var body hostPayload
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	normalizeHostPayload(&body)
	if body.Hostname == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Hostname is required", "INVALID_HOSTNAME")
		return
	}
	if body.Name == "" {
		body.Name = body.Hostname
	}
	if !validProtocol(body.Protocol) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Unsupported protocol", "INVALID_PROTOCOL")
		return
	}
	if body.Port < 1 || body.Port > 65535 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Port must be between 1 and 65535", "INVALID_PORT")
		return
	}

	var secEnc, passEnc string
	var err error
	if body.AuthSecret != nil && *body.AuthSecret != "" && s.box != nil {
		secEnc, err = s.box.Seal(*body.AuthSecret)
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to encrypt auth secret")
			return
		}
	}
	if body.AuthPassphrase != nil && *body.AuthPassphrase != "" && s.box != nil {
		passEnc, err = s.box.Seal(*body.AuthPassphrase)
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to encrypt passphrase")
			return
		}
	}

	tagsJSON, _ := json.Marshal(cleanTags(body.Tags))
	configJSON, _ := json.Marshal(body.Config)
	id := uuid.NewString()
	_, err = s.db.W.ExecContext(r.Context(),
		`INSERT INTO hosts (
			id, user_id, group_id, category, name, hostname, port, protocol, username,
			auth_type, auth_secret_enc, auth_passphrase_enc, credential_id, config_json, tags_json, notes
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, u.ID, nullableID(body.GroupID), body.Category, body.Name, body.Hostname, body.Port, body.Protocol,
		body.Username, body.AuthType, secEnc, passEnc, nullableID(body.CredentialID), string(configJSON), string(tagsJSON), body.Notes,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to create host")
		return
	}
	h, err := s.GetByID(r.Context(), u.ID, id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Created host could not be loaded")
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"host": h})
}

func (s *Service) handleUpdateHost(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	existing, err := s.ResolveByID(r.Context(), u.ID, id)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "Failed to load host")
		return
	}

	var body hostPayload
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	normalizeHostPayload(&body)
	if body.Hostname == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Hostname is required", "INVALID_HOSTNAME")
		return
	}
	if body.Name == "" {
		body.Name = body.Hostname
	}
	if !validProtocol(body.Protocol) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Unsupported protocol", "INVALID_PROTOCOL")
		return
	}
	if body.Port < 1 || body.Port > 65535 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Port must be between 1 and 65535", "INVALID_PORT")
		return
	}

	secret := existing.AuthSecret
	if body.AuthSecret != nil && *body.AuthSecret != "" {
		secret = *body.AuthSecret
	}
	passphrase := existing.AuthPassphrase
	if body.AuthPassphrase != nil && *body.AuthPassphrase != "" {
		passphrase = *body.AuthPassphrase
	}
	var secEnc, passEnc string
	if secret != "" && s.box != nil {
		secEnc, err = s.box.Seal(secret)
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to seal auth secret")
			return
		}
	}
	if passphrase != "" && s.box != nil {
		passEnc, err = s.box.Seal(passphrase)
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to seal passphrase")
			return
		}
	}

	tagsJSON, _ := json.Marshal(cleanTags(body.Tags))
	configJSON, _ := json.Marshal(body.Config)
	_, err = s.db.W.ExecContext(r.Context(),
		`UPDATE hosts
		 SET group_id = ?, category = ?, name = ?, hostname = ?, port = ?, protocol = ?, username = ?,
		     auth_type = ?, auth_secret_enc = ?, auth_passphrase_enc = ?, credential_id = ?,
		     config_json = ?, tags_json = ?, notes = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
		 WHERE id = ? AND user_id = ?`,
		nullableID(body.GroupID), body.Category, body.Name, body.Hostname, body.Port, body.Protocol,
		body.Username, body.AuthType, secEnc, passEnc, nullableID(body.CredentialID),
		string(configJSON), string(tagsJSON), body.Notes, id, u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update host")
		return
	}
	h, err := s.GetByID(r.Context(), u.ID, id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Updated host could not be loaded")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"host": h})
}

func (s *Service) handleDeleteHost(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	res, err := s.db.W.ExecContext(r.Context(), `DELETE FROM hosts WHERE id = ? AND user_id = ?`, id, u.ID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete host")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Service) handleTestHost(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	h, err := s.GetByID(r.Context(), u.ID, r.PathValue("id"))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "Failed to load host")
		return
	}
	res := probeTCP(r.Context(), h.Hostname, h.Port)
	httpx.WriteJSON(w, http.StatusOK, res)
}

func (s *Service) handleTestRaw(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Hostname string `json:"hostname"`
		Port     int    `json:"port"`
		Protocol string `json:"protocol"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Hostname = strings.TrimSpace(body.Hostname)
	if body.Port <= 0 {
		body.Port = defaultPort(body.Protocol)
	}
	if body.Hostname == "" || body.Port < 1 || body.Port > 65535 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Valid hostname and port are required", "BAD_REQUEST")
		return
	}
	res := probeTCP(r.Context(), body.Hostname, body.Port)
	httpx.WriteJSON(w, http.StatusOK, res)
}

func (s *Service) handleListGroups(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT id, name, icon, sort_order, created_at FROM host_groups WHERE user_id = ? ORDER BY sort_order ASC, lower(name) ASC`,
		u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load groups")
		return
	}
	defer rows.Close()

	groups := make([]Group, 0)
	for rows.Next() {
		var g Group
		if err := rows.Scan(&g.ID, &g.Name, &g.Icon, &g.SortOrder, &g.CreatedAt); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode groups")
			return
		}
		groups = append(groups, g)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"groups": groups})
}

func (s *Service) handleCreateGroup(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	var body struct {
		Name string `json:"name"`
		Icon string `json:"icon"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	if body.Name == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Group name is required", "INVALID_NAME")
		return
	}
	if strings.TrimSpace(body.Icon) == "" {
		body.Icon = "dns"
	}
	id := uuid.NewString()
	_, err := s.db.W.ExecContext(r.Context(),
		`INSERT INTO host_groups (id, user_id, name, icon) VALUES (?, ?, ?, ?)`,
		id, u.ID, body.Name, strings.TrimSpace(body.Icon),
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to create group")
		return
	}
	var g Group
	_ = s.db.R.QueryRowContext(r.Context(),
		`SELECT id, name, icon, sort_order, created_at FROM host_groups WHERE id = ?`, id,
	).Scan(&g.ID, &g.Name, &g.Icon, &g.SortOrder, &g.CreatedAt)
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"group": g})
}

func (s *Service) handleUpdateGroup(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	var body struct {
		Name string `json:"name"`
		Icon string `json:"icon"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	if body.Name == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Group name is required", "INVALID_NAME")
		return
	}
	if strings.TrimSpace(body.Icon) == "" {
		body.Icon = "dns"
	}
	res, err := s.db.W.ExecContext(r.Context(),
		`UPDATE host_groups SET name = ?, icon = ? WHERE id = ? AND user_id = ?`,
		body.Name, strings.TrimSpace(body.Icon), id, u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update group")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "Group not found", "NOT_FOUND")
		return
	}
	var g Group
	_ = s.db.R.QueryRowContext(r.Context(),
		`SELECT id, name, icon, sort_order, created_at FROM host_groups WHERE id = ?`, id,
	).Scan(&g.ID, &g.Name, &g.Icon, &g.SortOrder, &g.CreatedAt)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"group": g})
}

func (s *Service) handleDeleteGroup(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	res, err := s.db.W.ExecContext(r.Context(), `DELETE FROM host_groups WHERE id = ? AND user_id = ?`, id, u.ID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete group")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "Group not found", "NOT_FOUND")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func probeTCP(ctx context.Context, host string, port int) map[string]any {
	addr := net.JoinHostPort(host, strconv.Itoa(port))
	dialer := &net.Dialer{Timeout: 4 * time.Second}
	start := time.Now()
	conn, err := dialer.DialContext(ctx, "tcp", addr)
	latency := time.Since(start).Milliseconds()
	if err != nil {
		return map[string]any{
			"reachable": false,
			"latencyMs": latency,
			"error":     fmt.Sprintf("Could not reach %s: %v", addr, err),
		}
	}
	_ = conn.Close()
	return map[string]any{
		"reachable": true,
		"latencyMs": latency,
	}
}

func normalizeHostPayload(p *hostPayload) {
	p.Name = strings.TrimSpace(p.Name)
	p.Hostname = strings.TrimSpace(p.Hostname)
	p.Protocol = strings.ToLower(strings.TrimSpace(p.Protocol))
	p.Category = strings.ToLower(strings.TrimSpace(p.Category))
	p.Username = strings.TrimSpace(p.Username)
	p.AuthType = strings.ToLower(strings.TrimSpace(p.AuthType))
	p.Notes = strings.TrimSpace(p.Notes)
	if p.Protocol == "" {
		p.Protocol = ProtoSSH
	}
	if p.Category == "" {
		if p.Protocol == ProtoProxmox || p.Protocol == ProtoDocker || p.Protocol == ProtoJetKVM {
			p.Category = CategoryPlatform
		} else {
			p.Category = CategoryRemote
		}
	}
	if p.AuthType == "" {
		if p.Protocol == ProtoProxmox || p.Protocol == ProtoJetKVM {
			p.AuthType = AuthAPIToken
		} else {
			p.AuthType = AuthPassword
		}
	}
	if p.Port <= 0 {
		p.Port = defaultPort(p.Protocol)
	}
	if p.Config == nil {
		p.Config = map[string]any{}
	}
}

func defaultPort(proto string) int {
	switch strings.ToLower(strings.TrimSpace(proto)) {
	case ProtoVNC, ProtoARD:
		return 5900
	case ProtoProxmox:
		return 8006
	case ProtoJetKVM:
		return 443
	default:
		return 22
	}
}

func validProtocol(proto string) bool {
	switch proto {
	case ProtoSSH, ProtoSFTP, ProtoVNC, ProtoARD, ProtoProxmox, ProtoDocker, ProtoJetKVM:
		return true
	default:
		return false
	}
}

func cleanTags(tags []string) []string {
	out := make([]string, 0, len(tags))
	seen := map[string]struct{}{}
	for _, t := range tags {
		t = strings.TrimSpace(t)
		if t == "" {
			continue
		}
		key := strings.ToLower(t)
		if _, ok := seen[key]; ok {
			continue
		}
		seen[key] = struct{}{}
		out = append(out, t)
	}
	return out
}

func nullableID(id *string) any {
	if id == nil || strings.TrimSpace(*id) == "" {
		return nil
	}
	return strings.TrimSpace(*id)
}
