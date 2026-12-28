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
	"github.com/google/uuid"
)

const (
	ProtoSSH     = "ssh"
	ProtoVNC     = "vnc"
	ProtoARD     = "ard"
	ProtoProxmox = "proxmox"
	ProtoJetKVM  = "jetkvm"
)

// Group organizes hosts in the Servers tab.
type Group struct {
	ID        string `json:"id"`
	Name      string `json:"name"`
	Icon      string `json:"icon"`
	SortOrder int    `json:"sortOrder"`
	CreatedAt string `json:"createdAt"`
}

// Host represents a remote target (SSH server, VNC/ARD host, Proxmox node, or JetKVM).
type Host struct {
	ID                 string   `json:"id"`
	GroupID            *string  `json:"groupId,omitempty"`
	Name               string   `json:"name"`
	Hostname           string   `json:"hostname"`
	Port               int      `json:"port"`
	Protocol           string   `json:"protocol"`
	Username           string   `json:"username"`
	CredentialID       *string  `json:"credentialId,omitempty"`
	Tags               []string `json:"tags"`
	Notes              string   `json:"notes"`
	HostKeyFingerprint string   `json:"hostKeyFingerprint,omitempty"`
	LastConnectedAt    *string  `json:"lastConnectedAt,omitempty"`
	CreatedAt          string   `json:"createdAt"`
	UpdatedAt          string   `json:"updatedAt"`
}

// Service manages hosts and groups.
type Service struct {
	db *dbx.DB
}

// New creates a hosts Service.
func New(db *dbx.DB) *Service {
	return &Service{db: db}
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

// GetByID loads a single host owned by userID.
func (s *Service) GetByID(ctx context.Context, userID int64, id string) (Host, error) {
	var h Host
	var groupID, credID, lastConn sql.NullString
	var tagsJSON string
	err := s.db.R.QueryRowContext(ctx,
		`SELECT id, group_id, name, hostname, port, protocol, username, credential_id, tags_json, notes,
		        host_key_fingerprint, last_connected_at, created_at, updated_at
		 FROM hosts WHERE id = ? AND user_id = ?`,
		id, userID,
	).Scan(
		&h.ID, &groupID, &h.Name, &h.Hostname, &h.Port, &h.Protocol,
		&h.Username, &credID, &tagsJSON, &h.Notes,
		&h.HostKeyFingerprint, &lastConn, &h.CreatedAt, &h.UpdatedAt,
	)
	if err != nil {
		return Host{}, err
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
	return h, nil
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
		`SELECT id, group_id, name, hostname, port, protocol, username, credential_id, tags_json, notes,
		        host_key_fingerprint, last_connected_at, created_at, updated_at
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
		var tagsJSON string
		if err := rows.Scan(
			&h.ID, &groupID, &h.Name, &h.Hostname, &h.Port, &h.Protocol,
			&h.Username, &credID, &tagsJSON, &h.Notes,
			&h.HostKeyFingerprint, &lastConn, &h.CreatedAt, &h.UpdatedAt,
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
		items = append(items, h)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"hosts": items})
}

type hostPayload struct {
	GroupID      *string  `json:"groupId"`
	Name         string   `json:"name"`
	Hostname     string   `json:"hostname"`
	Port         int      `json:"port"`
	Protocol     string   `json:"protocol"`
	Username     string   `json:"username"`
	CredentialID *string  `json:"credentialId"`
	Tags         []string `json:"tags"`
	Notes        string   `json:"notes"`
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

	tagsJSON, _ := json.Marshal(cleanTags(body.Tags))
	id := uuid.NewString()
	_, err := s.db.W.ExecContext(r.Context(),
		`INSERT INTO hosts (id, user_id, group_id, name, hostname, port, protocol, username, credential_id, tags_json, notes)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, u.ID, nullableID(body.GroupID), body.Name, body.Hostname, body.Port, body.Protocol,
		body.Username, nullableID(body.CredentialID), string(tagsJSON), body.Notes,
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
	if _, err := s.GetByID(r.Context(), u.ID, id); err != nil {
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

	tagsJSON, _ := json.Marshal(cleanTags(body.Tags))
	_, err := s.db.W.ExecContext(r.Context(),
		`UPDATE hosts
		 SET group_id = ?, name = ?, hostname = ?, port = ?, protocol = ?, username = ?, credential_id = ?,
		     tags_json = ?, notes = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
		 WHERE id = ? AND user_id = ?`,
		nullableID(body.GroupID), body.Name, body.Hostname, body.Port, body.Protocol,
		body.Username, nullableID(body.CredentialID), string(tagsJSON), body.Notes, id, u.ID,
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
	p.Username = strings.TrimSpace(p.Username)
	p.Notes = strings.TrimSpace(p.Notes)
	if p.Protocol == "" {
		p.Protocol = ProtoSSH
	}
	if p.Port <= 0 {
		p.Port = defaultPort(p.Protocol)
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
	case ProtoSSH, ProtoVNC, ProtoARD, ProtoProxmox, ProtoJetKVM:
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
