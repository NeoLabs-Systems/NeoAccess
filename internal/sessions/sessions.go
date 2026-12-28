package sessions

import (
	"context"
	"net/http"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

// ActiveSession summarizes an open remote connection for status/audit views.
type ActiveSession struct {
	ID         string `json:"id"`
	UserID     int64  `json:"userId"`
	HostID     string `json:"hostId"`
	HostName   string `json:"hostName"`
	Protocol   string `json:"protocol"`
	RemoteAddr string `json:"remoteAddr"`
	StartedAt  string `json:"startedAt"`
}

// Registry tracks active remote sessions and writes lightweight audit entries.
type Registry struct {
	db     *dbx.DB
	mu     sync.RWMutex
	active map[string]ActiveSession
}

// NewRegistry creates a session Registry.
func NewRegistry(db *dbx.DB) *Registry {
	return &Registry{
		db:     db,
		active: map[string]ActiveSession{},
	}
}

// Register mounts read-only session status endpoints on mux.
func (r *Registry) Register(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /api/sessions/active", authSvc.RequireAuth(r.handleListActive))
}

// Track adds an active session and logs a connect audit event.
func (r *Registry) Track(ctx context.Context, sess ActiveSession) {
	if sess.StartedAt == "" {
		sess.StartedAt = time.Now().UTC().Format(time.RFC3339)
	}
	r.mu.Lock()
	r.active[sess.ID] = sess
	r.mu.Unlock()

	_, _ = r.db.W.ExecContext(ctx,
		`INSERT INTO audit_logs (user_id, host_id, action, remote_addr, details) VALUES (?, ?, ?, ?, ?)`,
		sess.UserID, sess.HostID, sess.Protocol+".connect", sess.RemoteAddr, sess.HostName,
	)
}

// Untrack removes an active session and logs a disconnect audit event.
func (r *Registry) Untrack(ctx context.Context, sessionID string) {
	r.mu.Lock()
	sess, ok := r.active[sessionID]
	if ok {
		delete(r.active, sessionID)
	}
	r.mu.Unlock()
	if !ok {
		return
	}
	_, _ = r.db.W.ExecContext(ctx,
		`INSERT INTO audit_logs (user_id, host_id, action, remote_addr, details) VALUES (?, ?, ?, ?, ?)`,
		sess.UserID, sess.HostID, sess.Protocol+".disconnect", sess.RemoteAddr, sess.HostName,
	)
}

func (r *Registry) handleListActive(w http.ResponseWriter, req *http.Request) {
	u, _ := auth.UserFromContext(req.Context())
	r.mu.RLock()
	items := make([]ActiveSession, 0)
	for _, s := range r.active {
		if s.UserID == u.ID {
			items = append(items, s)
		}
	}
	r.mu.RUnlock()
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"sessions": items})
}
