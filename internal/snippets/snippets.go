package snippets

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"strings"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/google/uuid"
)

// Snippet is a reusable shell command or short script, optionally bound to a
// default target server (HostID).
type Snippet struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	Description string   `json:"description"`
	Command     string   `json:"command"`
	Tags        []string `json:"tags"`
	HostID      *string  `json:"hostId,omitempty"`
	CreatedAt   string   `json:"createdAt"`
	UpdatedAt   string   `json:"updatedAt"`
}

// Service manages saved command snippets.
type Service struct {
	db *dbx.DB
}

// New creates a snippets Service.
func New(db *dbx.DB) *Service {
	return &Service{db: db}
}

// Register mounts snippet endpoints on mux.
func (s *Service) Register(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /api/snippets", authSvc.RequireAuth(s.handleList))
	mux.HandleFunc("POST /api/snippets", authSvc.RequireAuth(s.handleCreate))
	mux.HandleFunc("PUT /api/snippets/{id}", authSvc.RequireAuth(s.handleUpdate))
	mux.HandleFunc("DELETE /api/snippets/{id}", authSvc.RequireAuth(s.handleDelete))
}

func (s *Service) handleList(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT id, name, description, command, tags_json, host_id, created_at, updated_at
		 FROM snippets WHERE user_id = ? ORDER BY lower(name) ASC`,
		u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load snippets")
		return
	}
	defer rows.Close()

	items := make([]Snippet, 0)
	for rows.Next() {
		var sn Snippet
		var tagsJSON string
		var hostID sql.NullString
		if err := rows.Scan(&sn.ID, &sn.Name, &sn.Description, &sn.Command, &tagsJSON, &hostID, &sn.CreatedAt, &sn.UpdatedAt); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode snippets")
			return
		}
		if hostID.Valid && strings.TrimSpace(hostID.String) != "" {
			v := hostID.String
			sn.HostID = &v
		}
		_ = json.Unmarshal([]byte(tagsJSON), &sn.Tags)
		if sn.Tags == nil {
			sn.Tags = []string{}
		}
		items = append(items, sn)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"snippets": items})
}

func (s *Service) handleCreate(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	var body struct {
		Name        string   `json:"name"`
		Description string   `json:"description"`
		Command     string   `json:"command"`
		Tags        []string `json:"tags"`
		HostID      *string  `json:"hostId"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	body.Description = strings.TrimSpace(body.Description)
	if body.Name == "" || strings.TrimSpace(body.Command) == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Name and command are required", "INVALID_SNIPPET")
		return
	}
	hostID, ok := s.validateHostID(r.Context(), u.ID, body.HostID)
	if !ok {
		httpx.ErrorCode(w, http.StatusBadRequest, "Selected server was not found", "INVALID_HOST")
		return
	}
	tagsJSON, _ := json.Marshal(cleanTags(body.Tags))
	id := uuid.NewString()
	_, err := s.db.W.ExecContext(r.Context(),
		`INSERT INTO snippets (id, user_id, name, description, command, tags_json, host_id) VALUES (?, ?, ?, ?, ?, ?, ?)`,
		id, u.ID, body.Name, body.Description, body.Command, string(tagsJSON), hostID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to save snippet")
		return
	}
	sn, err := s.getByID(r.Context(), u.ID, id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Saved snippet could not be loaded")
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"snippet": sn})
}

func (s *Service) handleUpdate(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	if _, err := s.getByID(r.Context(), u.ID, id); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			httpx.ErrorCode(w, http.StatusNotFound, "Snippet not found", "NOT_FOUND")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "Failed to load snippet")
		return
	}
	var body struct {
		Name        string   `json:"name"`
		Description string   `json:"description"`
		Command     string   `json:"command"`
		Tags        []string `json:"tags"`
		HostID      *string  `json:"hostId"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	body.Description = strings.TrimSpace(body.Description)
	if body.Name == "" || strings.TrimSpace(body.Command) == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Name and command are required", "INVALID_SNIPPET")
		return
	}
	hostID, ok := s.validateHostID(r.Context(), u.ID, body.HostID)
	if !ok {
		httpx.ErrorCode(w, http.StatusBadRequest, "Selected server was not found", "INVALID_HOST")
		return
	}
	tagsJSON, _ := json.Marshal(cleanTags(body.Tags))
	_, err := s.db.W.ExecContext(r.Context(),
		`UPDATE snippets
		 SET name = ?, description = ?, command = ?, tags_json = ?, host_id = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
		 WHERE id = ? AND user_id = ?`,
		body.Name, body.Description, body.Command, string(tagsJSON), hostID, id, u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update snippet")
		return
	}
	sn, err := s.getByID(r.Context(), u.ID, id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Updated snippet could not be loaded")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"snippet": sn})
}

func (s *Service) handleDelete(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	res, err := s.db.W.ExecContext(r.Context(), `DELETE FROM snippets WHERE id = ? AND user_id = ?`, id, u.ID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete snippet")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "Snippet not found", "NOT_FOUND")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Service) validateHostID(ctx context.Context, userID int64, raw *string) (sql.NullString, bool) {
	if raw == nil {
		return sql.NullString{}, true
	}
	trimmed := strings.TrimSpace(*raw)
	if trimmed == "" {
		return sql.NullString{}, true
	}
	var exists int
	err := s.db.R.QueryRowContext(
		ctx,
		`SELECT 1 FROM hosts WHERE id = ? AND user_id = ?`,
		trimmed, userID,
	).Scan(&exists)
	if err != nil {
		return sql.NullString{}, false
	}
	return sql.NullString{String: trimmed, Valid: true}, true
}

func (s *Service) getByID(ctx context.Context, userID int64, id string) (Snippet, error) {
	var sn Snippet
	var tagsJSON string
	var hostID sql.NullString
	err := s.db.R.QueryRowContext(ctx,
		`SELECT id, name, description, command, tags_json, host_id, created_at, updated_at
		 FROM snippets WHERE id = ? AND user_id = ?`,
		id, userID,
	).Scan(&sn.ID, &sn.Name, &sn.Description, &sn.Command, &tagsJSON, &hostID, &sn.CreatedAt, &sn.UpdatedAt)
	if err != nil {
		return Snippet{}, err
	}
	if hostID.Valid && strings.TrimSpace(hostID.String) != "" {
		v := hostID.String
		sn.HostID = &v
	}
	_ = json.Unmarshal([]byte(tagsJSON), &sn.Tags)
	if sn.Tags == nil {
		sn.Tags = []string{}
	}
	return sn, nil
}

func cleanTags(tags []string) []string {
	out := make([]string, 0, len(tags))
	seen := map[string]struct{}{}
	for _, t := range tags {
		t = strings.TrimSpace(t)
		if t == "" {
			continue
		}
		k := strings.ToLower(t)
		if _, ok := seen[k]; ok {
			continue
		}
		seen[k] = struct{}{}
		out = append(out, t)
	}
	return out
}
