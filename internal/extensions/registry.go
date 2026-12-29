// Package extensions provides NeoAccess's modular, dynamic plugin architecture.
// Extensions register a declarative Manifest (including typed ConfigField
// schemas), optional HTTP routes, and session lifecycle hooks (OnSessionStart,
// OnSessionChunk, OnSessionEnd). Hooks only fire when an extension is enabled
// for the active user.
package extensions

import (
	"context"
	"database/sql"
	"encoding/json"
	"net/http"
	"sort"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

// ConfigField describes one dynamic setting rendered by the Extensions UI.
type ConfigField struct {
	Key          string   `json:"key"`
	Label        string   `json:"label"`
	Description  string   `json:"description,omitempty"`
	Type         string   `json:"type"` // "bool" | "int" | "string" | "select"
	DefaultValue any      `json:"defaultValue"`
	Options      []string `json:"options,omitempty"`
}

// Manifest declares static metadata and capabilities for an Extension.
type Manifest struct {
	ID             string        `json:"id"`
	Name           string        `json:"name"`
	Description    string        `json:"description"`
	Category       string        `json:"category"` // "recording" | "automation" | "security" | "integration"
	Version        string        `json:"version"`
	Author         string        `json:"author"`
	Icon           string        `json:"icon"` // logical icon token mapped by Flutter UI
	HasWorkspace   bool          `json:"hasWorkspace"`
	WorkspaceLabel string        `json:"workspaceLabel,omitempty"`
	WorkspaceIcon  string        `json:"workspaceIcon,omitempty"`
	DefaultEnabled bool          `json:"defaultEnabled"`
	Capabilities   []string      `json:"capabilities"`
	ConfigSchema   []ConfigField `json:"configSchema,omitempty"`
}

// SessionEvent carries metadata for session start/end lifecycle hooks.
type SessionEvent struct {
	SessionID string
	UserID    int64
	HostID    string
	HostName  string
	Protocol  string // "ssh" | "vnc" | "ard"
	Cols      int
	Rows      int
	Timestamp time.Time
}

// ChunkEvent carries a live output/frame chunk during an active session.
type ChunkEvent struct {
	SessionID string
	UserID    int64
	Protocol  string
	Stream    string // "stdout" | "stderr" | "frame"
	Data      []byte
	Timestamp time.Time
}

// Extension is the contract implemented by every NeoAccess extension/plugin.
type Extension interface {
	Manifest() Manifest
	RegisterRoutes(mux *http.ServeMux, authSvc *auth.Service, reg *Registry)
	OnSessionStart(ctx context.Context, cfg map[string]any, ev SessionEvent)
	OnSessionChunk(ctx context.Context, cfg map[string]any, ev ChunkEvent)
	OnSessionEnd(ctx context.Context, cfg map[string]any, ev SessionEvent)
}

// BaseExtension provides no-op defaults for optional lifecycle hooks so new
// extensions only implement the hooks they need.
type BaseExtension struct{}

func (BaseExtension) RegisterRoutes(_ *http.ServeMux, _ *auth.Service, _ *Registry)      {}
func (BaseExtension) OnSessionStart(_ context.Context, _ map[string]any, _ SessionEvent) {}
func (BaseExtension) OnSessionChunk(_ context.Context, _ map[string]any, _ ChunkEvent)   {}
func (BaseExtension) OnSessionEnd(_ context.Context, _ map[string]any, _ SessionEvent)   {}

// State is the persisted per-user enablement and configuration for an extension.
type State struct {
	Enabled   bool           `json:"enabled"`
	Config    map[string]any `json:"config"`
	UpdatedAt string         `json:"updatedAt,omitempty"`
}

// ExtensionView is the API response model combining Manifest + live user State.
type ExtensionView struct {
	Manifest
	Enabled   bool           `json:"enabled"`
	Config    map[string]any `json:"config"`
	UpdatedAt string         `json:"updatedAt,omitempty"`
}

// Registry manages registered extensions, their per-user state, and event fan-out.
type Registry struct {
	db *dbx.DB

	mu         sync.RWMutex
	extensions map[string]Extension
	order      []string
}

// NewRegistry creates an Extension Registry backed by SQLite.
func NewRegistry(db *dbx.DB) *Registry {
	return &Registry{
		db:         db,
		extensions: make(map[string]Extension),
	}
}

// Register adds an extension to the registry.
func (r *Registry) Register(ext Extension) {
	m := ext.Manifest()
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, exists := r.extensions[m.ID]; !exists {
		r.order = append(r.order, m.ID)
	}
	r.extensions[m.ID] = ext
}

// RegisterRoutes mounts core extension management endpoints and delegates to
// each registered extension to mount its own endpoints.
func (r *Registry) RegisterRoutes(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /api/extensions", authSvc.RequireAuth(r.handleList))
	mux.HandleFunc("PUT /api/extensions/{id}", authSvc.RequireAuth(r.handleUpdate))

	r.mu.RLock()
	exts := make([]Extension, 0, len(r.order))
	for _, id := range r.order {
		exts = append(exts, r.extensions[id])
	}
	r.mu.RUnlock()

	for _, ext := range exts {
		ext.RegisterRoutes(mux, authSvc, r)
	}
}

// StateFor returns the effective state (merged with Manifest defaults) for a user.
func (r *Registry) StateFor(ctx context.Context, userID int64, extID string) State {
	r.mu.RLock()
	ext, ok := r.extensions[extID]
	r.mu.RUnlock()
	if !ok {
		return State{Config: map[string]any{}}
	}
	m := ext.Manifest()
	cfg := defaultConfig(m)
	st := State{
		Enabled: m.DefaultEnabled,
		Config:  cfg,
	}

	var enabled int
	var cfgJSON, updatedAt string
	err := r.db.R.QueryRowContext(ctx,
		`SELECT enabled, config_json, updated_at FROM extension_states WHERE user_id = ? AND extension_id = ?`,
		userID, extID,
	).Scan(&enabled, &cfgJSON, &updatedAt)
	if err == nil {
		st.Enabled = enabled != 0
		st.UpdatedAt = updatedAt
		var saved map[string]any
		if json.Unmarshal([]byte(cfgJSON), &saved) == nil {
			for k, v := range saved {
				st.Config[k] = v
			}
		}
	} else if err != sql.ErrNoRows {
		return st
	}
	return st
}

// EmitSessionStart dispatches a session start event to all enabled extensions for ev.UserID.
func (r *Registry) EmitSessionStart(ctx context.Context, ev SessionEvent) {
	if ev.Timestamp.IsZero() {
		ev.Timestamp = time.Now().UTC()
	}
	for _, ext := range r.snapshot() {
		st := r.StateFor(ctx, ev.UserID, ext.Manifest().ID)
		if st.Enabled {
			ext.OnSessionStart(ctx, st.Config, ev)
		}
	}
}

// EmitSessionChunk dispatches a session data chunk to all enabled extensions for ev.UserID.
func (r *Registry) EmitSessionChunk(ctx context.Context, ev ChunkEvent) {
	if ev.Timestamp.IsZero() {
		ev.Timestamp = time.Now().UTC()
	}
	for _, ext := range r.snapshot() {
		st := r.StateFor(ctx, ev.UserID, ext.Manifest().ID)
		if st.Enabled {
			ext.OnSessionChunk(ctx, st.Config, ev)
		}
	}
}

// EmitSessionEnd dispatches a session end event to all enabled extensions for ev.UserID.
func (r *Registry) EmitSessionEnd(ctx context.Context, ev SessionEvent) {
	if ev.Timestamp.IsZero() {
		ev.Timestamp = time.Now().UTC()
	}
	for _, ext := range r.snapshot() {
		st := r.StateFor(ctx, ev.UserID, ext.Manifest().ID)
		if st.Enabled {
			ext.OnSessionEnd(ctx, st.Config, ev)
		}
	}
}

func (r *Registry) snapshot() []Extension {
	r.mu.RLock()
	defer r.mu.RUnlock()
	out := make([]Extension, 0, len(r.order))
	for _, id := range r.order {
		out = append(out, r.extensions[id])
	}
	return out
}

// ListForUser returns all registered extensions with their per-user state.
func (r *Registry) ListForUser(ctx context.Context, userID int64) []ExtensionView {
	exts := r.snapshot()
	views := make([]ExtensionView, 0, len(exts))
	for _, ext := range exts {
		m := ext.Manifest()
		st := r.StateFor(ctx, userID, m.ID)
		views = append(views, ExtensionView{
			Manifest:  m,
			Enabled:   st.Enabled,
			Config:    st.Config,
			UpdatedAt: st.UpdatedAt,
		})
	}
	sort.SliceStable(views, func(i, j int) bool {
		return views[i].Name < views[j].Name
	})
	return views
}

func (r *Registry) handleList(w http.ResponseWriter, req *http.Request) {
	u, _ := auth.UserFromContext(req.Context())
	views := r.ListForUser(req.Context(), u.ID)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"extensions": views})
}

func (r *Registry) handleUpdate(w http.ResponseWriter, req *http.Request) {
	u, _ := auth.UserFromContext(req.Context())
	extID := req.PathValue("id")

	r.mu.RLock()
	ext, ok := r.extensions[extID]
	r.mu.RUnlock()
	if !ok {
		httpx.ErrorCode(w, http.StatusNotFound, "Extension not found", "NOT_FOUND")
		return
	}

	var body struct {
		Enabled *bool          `json:"enabled"`
		Config  map[string]any `json:"config"`
	}
	if err := json.NewDecoder(req.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}

	cur := r.StateFor(req.Context(), u.ID, extID)
	if body.Enabled != nil {
		cur.Enabled = *body.Enabled
	}
	if body.Config != nil {
		for k, v := range body.Config {
			cur.Config[k] = v
		}
	}

	cfgBytes, _ := json.Marshal(cur.Config)
	enabledInt := 0
	if cur.Enabled {
		enabledInt = 1
	}
	now := time.Now().UTC().Format(time.RFC3339)
	if _, err := r.db.W.ExecContext(req.Context(),
		`INSERT INTO extension_states (user_id, extension_id, enabled, config_json, updated_at)
		 VALUES (?, ?, ?, ?, ?)
		 ON CONFLICT(user_id, extension_id) DO UPDATE SET
		   enabled = excluded.enabled,
		   config_json = excluded.config_json,
		   updated_at = excluded.updated_at`,
		u.ID, extID, enabledInt, string(cfgBytes), now,
	); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to save extension state")
		return
	}

	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"extension": ExtensionView{
			Manifest:  ext.Manifest(),
			Enabled:   cur.Enabled,
			Config:    cur.Config,
			UpdatedAt: now,
		},
	})
}

func defaultConfig(m Manifest) map[string]any {
	cfg := make(map[string]any, len(m.ConfigSchema))
	for _, f := range m.ConfigSchema {
		cfg[f.Key] = f.DefaultValue
	}
	return cfg
}
