package oauth

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/google/uuid"
)

func (s *Service) registerAgentAPI(mux *http.ServeMux) {
	seenOptions := map[string]bool{}
	register := func(method, path, scope string, fn func(http.ResponseWriter, *http.Request, APIKey)) {
		mux.HandleFunc(method+" "+path, s.requireKey(scope, fn))
		if !seenOptions[path] {
			seenOptions[path] = true
			mux.HandleFunc("OPTIONS "+path, s.handlePreflight)
		}
	}

	register("GET", "/api/v1/me", "", s.v1Me)

	register("GET", "/api/v1/servers", "servers:read", s.v1ListServers)
	register("POST", "/api/v1/servers", "servers:write", s.v1CreateServer)
	register("PUT", "/api/v1/servers/{id}", "servers:write", s.v1UpdateServer)
	register("DELETE", "/api/v1/servers/{id}", "servers:write", s.v1DeleteServer)
	register("POST", "/api/v1/servers/{id}/test", "servers:read", s.v1TestServer)
	register("POST", "/api/v1/servers/{id}/exec", "ssh:exec", s.v1ExecServer)

	register("GET", "/api/v1/groups", "servers:read", s.v1ListGroups)
	register("POST", "/api/v1/groups", "servers:write", s.v1CreateGroup)

	register("GET", "/api/v1/snippets", "snippets:read", s.v1ListSnippets)
	register("POST", "/api/v1/snippets", "snippets:write", s.v1CreateSnippet)
	register("DELETE", "/api/v1/snippets/{id}", "snippets:write", s.v1DeleteSnippet)

	register("GET", "/api/v1/extensions", "extensions:read", s.v1ListExtensions)
}

func (s *Service) requireKey(scope string, next func(http.ResponseWriter, *http.Request, APIKey)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if openCORS(w, r) {
			return
		}
		key, err := s.authenticateAPIKey(r)
		if err != nil {
			httpx.WriteJSON(w, http.StatusUnauthorized, map[string]any{
				"error": map[string]any{
					"code":    "INVALID_API_KEY",
					"message": err.Error(),
				},
			})
			return
		}
		if scope != "" && !key.HasScope(scope) {
			writeMissingScope(w, key, scope)
			return
		}
		next(w, r, key)
	}
}

func writeMissingScope(w http.ResponseWriter, key APIKey, scope string) {
	httpx.WriteJSON(w, http.StatusForbidden, map[string]any{
		"error": map[string]any{
			"code":     "INSUFFICIENT_SCOPE",
			"message":  "This API key does not have the required scope: " + scope,
			"required": scope,
			"granted":  key.Scopes,
		},
	})
}

// setsStartupCommand reports whether cfg carries a command that runs in every
// terminal session, which makes it equivalent to ssh:exec.
func setsStartupCommand(cfg map[string]any) bool {
	v, ok := cfg["startupCommand"].(string)
	return ok && strings.TrimSpace(v) != ""
}

func (s *Service) v1Me(w http.ResponseWriter, r *http.Request, key APIKey) {
	var username, email, displayName string
	var isAdmin int
	err := s.db.R.QueryRowContext(
		r.Context(),
		`SELECT username, COALESCE(email, ''), COALESCE(display_name, ''), is_admin FROM users WHERE id = ?`,
		key.UserID,
	).Scan(&username, &email, &displayName, &isAdmin)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load user profile")
		return
	}
	role := "user"
	if isAdmin != 0 {
		role = "admin"
	}
	origin := s.publicOrigin(r)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"user": map[string]any{
			"id":          key.UserID,
			"username":    username,
			"email":       email,
			"displayName": displayName,
			"role":        role,
			"isAdmin":     isAdmin != 0,
		},
		"key": map[string]any{
			"id":        key.ID,
			"name":      key.Name,
			"clientId":  key.ClientID,
			"keyPrefix": key.KeyPrefix,
			"scopes":    key.Scopes,
			"expiresAt": key.ExpiresAt,
		},
		"baseUrl": origin + "/api/v1",
		"docsUrl": origin + "/api/docs",
	})
}

func (s *Service) v1ListServers(w http.ResponseWriter, r *http.Request, key APIKey) {
	rows, err := s.db.R.QueryContext(
		r.Context(),
		`SELECT id, group_id, category, name, hostname, port, protocol, username,
		        auth_type, auth_secret_enc != '', auth_passphrase_enc != '',
		        config_json, tags_json, notes, last_connected_at, created_at, updated_at
		 FROM hosts WHERE user_id = ? ORDER BY LOWER(name)`,
		key.UserID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to list servers")
		return
	}
	defer rows.Close()

	servers := make([]hosts.Host, 0)
	for rows.Next() {
		var h hosts.Host
		var groupID, lastConn sql.NullString
		var cfgJSON, tagsJSON string
		if err := rows.Scan(
			&h.ID, &groupID, &h.Category, &h.Name, &h.Hostname, &h.Port, &h.Protocol, &h.Username,
			&h.AuthType, &h.HasAuthSecret, &h.HasAuthPassphrase,
			&cfgJSON, &tagsJSON, &h.Notes, &lastConn, &h.CreatedAt, &h.UpdatedAt,
		); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode server")
			return
		}
		if groupID.Valid && groupID.String != "" {
			v := groupID.String
			h.GroupID = &v
		}
		if lastConn.Valid && lastConn.String != "" {
			v := lastConn.String
			h.LastConnectedAt = &v
		}
		_ = json.Unmarshal([]byte(cfgJSON), &h.Config)
		if h.Config == nil {
			h.Config = map[string]any{}
		}
		_ = json.Unmarshal([]byte(tagsJSON), &h.Tags)
		if h.Tags == nil {
			h.Tags = []string{}
		}
		servers = append(servers, h)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"servers": servers,
		"count":   len(servers),
	})
}

func (s *Service) v1CreateServer(w http.ResponseWriter, r *http.Request, key APIKey) {
	var body struct {
		Name      string         `json:"name"`
		Hostname  string         `json:"hostname"`
		Port      int            `json:"port"`
		Protocol  string         `json:"protocol"`
		Protocols []string       `json:"protocols"`
		Username  string         `json:"username"`
		GroupID   *string        `json:"groupId"`
		Tags      []string       `json:"tags"`
		Notes     string         `json:"notes"`
		Config    map[string]any `json:"config"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid JSON payload")
		return
	}
	if setsStartupCommand(body.Config) && !key.HasScope("ssh:exec") {
		writeMissingScope(w, key, "ssh:exec")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	body.Hostname = strings.TrimSpace(body.Hostname)
	if body.Name == "" || body.Hostname == "" {
		httpx.Error(w, http.StatusBadRequest, "name and hostname are required")
		return
	}
	proto := strings.ToLower(strings.TrimSpace(body.Protocol))
	if proto == "" {
		proto = hosts.ProtoSSH
	}
	port := body.Port
	if port <= 0 || port > 65535 {
		switch proto {
		case hosts.ProtoVNC, hosts.ProtoARD:
			port = 5900
		case hosts.ProtoProxmox:
			port = 8006
		case hosts.ProtoJetKVM:
			port = 443
		default:
			port = 22
		}
	}
	category := hosts.CategoryRemote
	if proto == hosts.ProtoProxmox || proto == hosts.ProtoJetKVM {
		category = hosts.CategoryPlatform
	}
	cfg := body.Config
	if cfg == nil {
		cfg = map[string]any{}
	}
	if len(body.Protocols) > 0 {
		cfg["protocols"] = body.Protocols
	}
	tags := body.Tags
	if tags == nil {
		tags = []string{}
	}
	cfgJSON, _ := json.Marshal(cfg)
	tagsJSON, _ := json.Marshal(tags)
	id := uuid.NewString()

	_, err := s.db.W.ExecContext(
		r.Context(),
		`INSERT INTO hosts (id, user_id, group_id, category, name, hostname, port, protocol, username, auth_type, config_json, tags_json, notes)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, key.UserID, body.GroupID, category, body.Name, body.Hostname, port, proto,
		strings.TrimSpace(body.Username), hosts.AuthPassword, string(cfgJSON), string(tagsJSON), strings.TrimSpace(body.Notes),
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to create server")
		return
	}
	h, err := s.hostsSvc.GetByID(r.Context(), key.UserID, id)
	if err != nil {
		httpx.WriteJSON(w, http.StatusCreated, map[string]any{"id": id})
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"server": h})
}

func (s *Service) v1UpdateServer(w http.ResponseWriter, r *http.Request, key APIKey) {
	id := strings.TrimSpace(r.PathValue("id"))
	existing, err := s.hostsSvc.GetByID(r.Context(), key.UserID, id)
	if errors.Is(err, sql.ErrNoRows) {
		httpx.Error(w, http.StatusNotFound, "Server not found")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load server")
		return
	}

	var body struct {
		Name      *string        `json:"name"`
		Hostname  *string        `json:"hostname"`
		Port      *int           `json:"port"`
		Protocol  *string        `json:"protocol"`
		Protocols []string       `json:"protocols"`
		Username  *string        `json:"username"`
		GroupID   *string        `json:"groupId"`
		Tags      []string       `json:"tags"`
		Notes     *string        `json:"notes"`
		Config    map[string]any `json:"config"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid JSON payload")
		return
	}

	name := existing.Name
	if body.Name != nil && strings.TrimSpace(*body.Name) != "" {
		name = strings.TrimSpace(*body.Name)
	}
	hostname := existing.Hostname
	if body.Hostname != nil && strings.TrimSpace(*body.Hostname) != "" {
		hostname = strings.TrimSpace(*body.Hostname)
	}
	port := existing.Port
	if body.Port != nil && *body.Port > 0 && *body.Port <= 65535 {
		port = *body.Port
	}
	proto := existing.Protocol
	if body.Protocol != nil && strings.TrimSpace(*body.Protocol) != "" {
		proto = strings.ToLower(strings.TrimSpace(*body.Protocol))
	}
	username := existing.Username
	if body.Username != nil {
		username = strings.TrimSpace(*body.Username)
	}
	// Repointing a server sends its stored password or token to the new address,
	// so with saved credentials that takes the scope that may already use them.
	hasCredentials := existing.HasAuthSecret || existing.CredentialID != nil
	repointed := hostname != existing.Hostname || port != existing.Port || proto != existing.Protocol ||
		username != existing.Username || len(body.Config) > 0
	if ((hasCredentials && repointed) || setsStartupCommand(body.Config)) && !key.HasScope("ssh:exec") {
		writeMissingScope(w, key, "ssh:exec")
		return
	}
	notes := existing.Notes
	if body.Notes != nil {
		notes = strings.TrimSpace(*body.Notes)
	}
	groupID := existing.GroupID
	if body.GroupID != nil {
		if strings.TrimSpace(*body.GroupID) == "" {
			groupID = nil
		} else {
			v := strings.TrimSpace(*body.GroupID)
			groupID = &v
		}
	}
	tags := existing.Tags
	if body.Tags != nil {
		tags = body.Tags
	}
	cfg := existing.Config
	if cfg == nil {
		cfg = map[string]any{}
	}
	for k, v := range body.Config {
		cfg[k] = v
	}
	if body.Protocols != nil {
		cfg["protocols"] = body.Protocols
	}
	cfgJSON, _ := json.Marshal(cfg)
	tagsJSON, _ := json.Marshal(tags)

	_, err = s.db.W.ExecContext(
		r.Context(),
		`UPDATE hosts SET name = ?, hostname = ?, port = ?, protocol = ?, username = ?, group_id = ?, config_json = ?, tags_json = ?, notes = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
		 WHERE id = ? AND user_id = ?`,
		name, hostname, port, proto, username, groupID, string(cfgJSON), string(tagsJSON), notes, id, key.UserID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update server")
		return
	}
	updated, err := s.hostsSvc.GetByID(r.Context(), key.UserID, id)
	if err != nil {
		httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"server": updated})
}

func (s *Service) v1DeleteServer(w http.ResponseWriter, r *http.Request, key APIKey) {
	id := strings.TrimSpace(r.PathValue("id"))
	res, err := s.db.W.ExecContext(r.Context(), `DELETE FROM hosts WHERE id = ? AND user_id = ?`, id, key.UserID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete server")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.Error(w, http.StatusNotFound, "Server not found")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true, "id": id})
}

func (s *Service) v1TestServer(w http.ResponseWriter, r *http.Request, key APIKey) {
	id := strings.TrimSpace(r.PathValue("id"))
	h, err := s.hostsSvc.GetByID(r.Context(), key.UserID, id)
	if errors.Is(err, sql.ErrNoRows) {
		httpx.Error(w, http.StatusNotFound, "Server not found")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load server")
		return
	}
	addr := net.JoinHostPort(h.Hostname, strconv.Itoa(h.Port))
	start := time.Now()
	d := net.Dialer{Timeout: 4 * time.Second}
	conn, dialErr := d.DialContext(r.Context(), "tcp", addr)
	ms := time.Since(start).Milliseconds()
	if dialErr != nil {
		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"id":        h.ID,
			"name":      h.Name,
			"address":   addr,
			"reachable": false,
			"error":     dialErr.Error(),
		})
		return
	}
	_ = conn.Close()
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"id":        h.ID,
		"name":      h.Name,
		"address":   addr,
		"reachable": true,
		"latencyMs": ms,
	})
}

func (s *Service) v1ExecServer(w http.ResponseWriter, r *http.Request, key APIKey) {
	if s.sshGW == nil {
		httpx.Error(w, http.StatusServiceUnavailable, "SSH gateway unavailable")
		return
	}
	id := strings.TrimSpace(r.PathValue("id"))
	var body struct {
		Command        string `json:"command"`
		TimeoutSeconds int    `json:"timeoutSeconds"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid JSON payload")
		return
	}
	body.Command = strings.TrimSpace(body.Command)
	if body.Command == "" {
		httpx.Error(w, http.StatusBadRequest, "command is required")
		return
	}
	resolved, err := s.hostsSvc.ResolveByID(r.Context(), key.UserID, id)
	if errors.Is(err, sql.ErrNoRows) {
		httpx.Error(w, http.StatusNotFound, "Server not found")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to resolve server")
		return
	}

	timeout := 30 * time.Second
	if body.TimeoutSeconds > 0 && body.TimeoutSeconds <= 120 {
		timeout = time.Duration(body.TimeoutSeconds) * time.Second
	}
	execCtx, cancel := context.WithTimeout(r.Context(), timeout)
	defer cancel()

	res, execErr := s.sshGW.ExecHost(execCtx, key.UserID, resolved, body.Command)
	payload := map[string]any{
		"serverId":   resolved.ID,
		"serverName": resolved.Name,
		"ok":         res.OK,
		"exitCode":   res.ExitCode,
		"stdout":     res.Stdout,
		"stderr":     res.Stderr,
		"durationMs": res.DurationMs,
	}
	if execErr != nil {
		payload["error"] = execErr.Error()
		httpx.WriteJSON(w, http.StatusBadGateway, payload)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, payload)
}

func (s *Service) v1ListGroups(w http.ResponseWriter, r *http.Request, key APIKey) {
	rows, err := s.db.R.QueryContext(
		r.Context(),
		`SELECT id, name, icon, sort_order, created_at FROM host_groups WHERE user_id = ? ORDER BY sort_order, LOWER(name)`,
		key.UserID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to list groups")
		return
	}
	defer rows.Close()
	groups := make([]hosts.Group, 0)
	for rows.Next() {
		var g hosts.Group
		if err := rows.Scan(&g.ID, &g.Name, &g.Icon, &g.SortOrder, &g.CreatedAt); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode group")
			return
		}
		groups = append(groups, g)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"groups": groups})
}

func (s *Service) v1CreateGroup(w http.ResponseWriter, r *http.Request, key APIKey) {
	var body struct {
		Name string `json:"name"`
		Icon string `json:"icon"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid JSON payload")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	if body.Name == "" {
		httpx.Error(w, http.StatusBadRequest, "name is required")
		return
	}
	id := uuid.NewString()
	_, err := s.db.W.ExecContext(
		r.Context(),
		`INSERT INTO host_groups (id, user_id, name, icon) VALUES (?, ?, ?, ?)`,
		id, key.UserID, body.Name, strings.TrimSpace(body.Icon),
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to create group")
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{
		"group": map[string]any{"id": id, "name": body.Name, "icon": strings.TrimSpace(body.Icon)},
	})
}

func (s *Service) v1ListSnippets(w http.ResponseWriter, r *http.Request, key APIKey) {
	rows, err := s.db.R.QueryContext(
		r.Context(),
		`SELECT id, name, description, command, tags_json, host_id, created_at, updated_at
		 FROM snippets WHERE user_id = ? ORDER BY LOWER(name)`,
		key.UserID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to list snippets")
		return
	}
	defer rows.Close()
	out := make([]map[string]any, 0)
	for rows.Next() {
		var id, name, desc, cmd, tagsJSON, createdAt, updatedAt string
		var hostID sql.NullString
		if err := rows.Scan(&id, &name, &desc, &cmd, &tagsJSON, &hostID, &createdAt, &updatedAt); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode snippet")
			return
		}
		var tags []string
		_ = json.Unmarshal([]byte(tagsJSON), &tags)
		if tags == nil {
			tags = []string{}
		}
		item := map[string]any{
			"id":          id,
			"name":        name,
			"description": desc,
			"command":     cmd,
			"tags":        tags,
			"createdAt":   createdAt,
			"updatedAt":   updatedAt,
		}
		if hostID.Valid && strings.TrimSpace(hostID.String) != "" {
			item["hostId"] = hostID.String
		}
		out = append(out, item)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"snippets": out})
}

func (s *Service) v1CreateSnippet(w http.ResponseWriter, r *http.Request, key APIKey) {
	var body struct {
		Name        string   `json:"name"`
		Description string   `json:"description"`
		Command     string   `json:"command"`
		Tags        []string `json:"tags"`
		HostID      *string  `json:"hostId"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid JSON payload")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	body.Command = strings.TrimSpace(body.Command)
	if body.Name == "" || body.Command == "" {
		httpx.Error(w, http.StatusBadRequest, "name and command are required")
		return
	}
	var hostID sql.NullString
	if body.HostID != nil && strings.TrimSpace(*body.HostID) != "" {
		trimmed := strings.TrimSpace(*body.HostID)
		var exists int
		if err := s.db.R.QueryRowContext(r.Context(), `SELECT 1 FROM hosts WHERE id = ? AND user_id = ?`, trimmed, key.UserID).Scan(&exists); err != nil {
			httpx.Error(w, http.StatusBadRequest, "hostId does not match any server owned by this user")
			return
		}
		hostID = sql.NullString{String: trimmed, Valid: true}
	}
	tags := body.Tags
	if tags == nil {
		tags = []string{}
	}
	tagsJSON, _ := json.Marshal(tags)
	id := uuid.NewString()
	_, err := s.db.W.ExecContext(
		r.Context(),
		`INSERT INTO snippets (id, user_id, name, description, command, tags_json, host_id) VALUES (?, ?, ?, ?, ?, ?, ?)`,
		id, key.UserID, body.Name, strings.TrimSpace(body.Description), body.Command, string(tagsJSON), hostID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to create snippet")
		return
	}
	respSnippet := map[string]any{
		"id":          id,
		"name":        body.Name,
		"description": strings.TrimSpace(body.Description),
		"command":     body.Command,
		"tags":        tags,
	}
	if hostID.Valid {
		respSnippet["hostId"] = hostID.String
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{
		"snippet": respSnippet,
	})
}

func (s *Service) v1DeleteSnippet(w http.ResponseWriter, r *http.Request, key APIKey) {
	id := strings.TrimSpace(r.PathValue("id"))
	res, err := s.db.W.ExecContext(r.Context(), `DELETE FROM snippets WHERE id = ? AND user_id = ?`, id, key.UserID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete snippet")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.Error(w, http.StatusNotFound, "Snippet not found")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true, "id": id})
}

func (s *Service) v1ListExtensions(w http.ResponseWriter, r *http.Request, key APIKey) {
	if s.extReg == nil {
		httpx.WriteJSON(w, http.StatusOK, map[string]any{"extensions": []any{}})
		return
	}
	items := s.extReg.ListForUser(r.Context(), key.UserID)
	out := make([]map[string]any, 0, len(items))
	for _, it := range items {
		out = append(out, map[string]any{
			"id":          it.ID,
			"name":        it.Name,
			"description": it.Description,
			"enabled":     it.Enabled,
		})
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"extensions": out})
}
