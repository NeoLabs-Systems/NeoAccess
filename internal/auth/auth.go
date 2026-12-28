package auth

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/passhash"
	"github.com/NeoLabs-Systems/neolabs-go/sessionx"
)

const sessionUserKey = "userId"

// User is the sanitized account representation returned to clients.
type User struct {
	ID        int64  `json:"id"`
	Username  string `json:"username"`
	Email     string `json:"email"`
	IsAdmin   bool   `json:"isAdmin"`
	CreatedAt string `json:"createdAt"`
}

// Service manages local accounts and session authentication.
type Service struct {
	db                *dbx.DB
	allowRegistration bool
}

// New creates an auth Service.
func New(db *dbx.DB, allowRegistration bool) *Service {
	return &Service{
		db:                db,
		allowRegistration: allowRegistration,
	}
}

type userCtxKey struct{}

// UserFromContext returns the authenticated user attached by RequireAuth.
func UserFromContext(ctx context.Context) (User, bool) {
	u, ok := ctx.Value(userCtxKey{}).(User)
	return u, ok
}

// CurrentUserID returns the signed-in user id from sessionx, or 0.
func CurrentUserID(r *http.Request) int64 {
	sess := sessionx.FromContext(r.Context())
	if sess == nil {
		return 0
	}
	id, ok := sess.Int64(sessionUserKey)
	if !ok || id <= 0 {
		return 0
	}
	return id
}

// Register mounts auth endpoints on mux.
func (s *Service) Register(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/auth/status", s.handleStatus)
	mux.HandleFunc("POST /api/auth/register", s.handleRegister)
	mux.HandleFunc("POST /api/auth/login", s.handleLogin)
	mux.HandleFunc("POST /api/auth/logout", s.handleLogout)
	mux.HandleFunc("GET /api/auth/me", s.RequireAuth(s.handleMe))
}

// RequireAuth ensures a valid session and attaches User to the request context.
func (s *Service) RequireAuth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		uid := CurrentUserID(r)
		if uid == 0 {
			httpx.ErrorCode(w, http.StatusUnauthorized, "Authentication required", "UNAUTHORIZED")
			return
		}
		u, err := s.getUserByID(r.Context(), uid)
		if err != nil {
			if errors.Is(err, sql.ErrNoRows) {
				if sess := sessionx.FromContext(r.Context()); sess != nil {
					sess.Destroy()
				}
				httpx.ErrorCode(w, http.StatusUnauthorized, "Session expired", "UNAUTHORIZED")
				return
			}
			httpx.Error(w, http.StatusInternalServerError, "Failed to load account")
			return
		}
		ctx := context.WithValue(r.Context(), userCtxKey{}, u)
		next(w, r.WithContext(ctx))
	}
}

func (s *Service) handleStatus(w http.ResponseWriter, r *http.Request) {
	var count int
	if err := s.db.R.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM users`).Scan(&count); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to check setup status")
		return
	}
	uid := CurrentUserID(r)
	var currentUser *User
	if uid > 0 {
		if u, err := s.getUserByID(r.Context(), uid); err == nil {
			currentUser = &u
		}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"needsSetup":        count == 0,
		"allowRegistration": count == 0 || s.allowRegistration,
		"authenticated":     currentUser != nil,
		"user":              currentUser,
	})
}

func (s *Service) handleRegister(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Username string `json:"username"`
		Email    string `json:"email"`
		Password string `json:"password"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Username = strings.TrimSpace(body.Username)
	body.Email = strings.TrimSpace(body.Email)
	if len(body.Username) < 2 || len(body.Username) > 64 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Username must be between 2 and 64 characters", "INVALID_USERNAME")
		return
	}
	if len(body.Password) < 8 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Password must be at least 8 characters", "WEAK_PASSWORD")
		return
	}

	var count int
	if err := s.db.R.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM users`).Scan(&count); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to check users")
		return
	}
	if count > 0 && !s.allowRegistration {
		httpx.ErrorCode(w, http.StatusForbidden, "Registration is disabled", "REGISTRATION_DISABLED")
		return
	}

	hash, err := passhash.Hash(body.Password, passhash.DefaultCost)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to secure password")
		return
	}
	isAdmin := 0
	if count == 0 {
		isAdmin = 1
	}

	res, err := s.db.W.ExecContext(r.Context(),
		`INSERT INTO users (username, email, password_hash, is_admin) VALUES (?, ?, ?, ?)`,
		body.Username, body.Email, hash, isAdmin,
	)
	if err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "unique") {
			httpx.ErrorCode(w, http.StatusConflict, "Username already exists", "USERNAME_TAKEN")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "Failed to create account")
		return
	}
	id, _ := res.LastInsertId()
	u, err := s.getUserByID(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Account created but failed to load")
		return
	}
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		sess.Regenerate()
		sess.Set(sessionUserKey, u.ID)
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"user": u})
}

func (s *Service) handleLogin(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Username string `json:"username"`
		Password string `json:"password"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Username = strings.TrimSpace(body.Username)
	if body.Username == "" || body.Password == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Username and password are required", "BAD_REQUEST")
		return
	}

	var u User
	var hash string
	var isAdmin int
	err := s.db.R.QueryRowContext(r.Context(),
		`SELECT id, username, email, password_hash, is_admin, created_at FROM users WHERE username = ? OR (email != '' AND lower(email) = lower(?))`,
		body.Username, body.Username,
	).Scan(&u.ID, &u.Username, &u.Email, &hash, &isAdmin, &u.CreatedAt)
	if err != nil || !passhash.Verify(hash, body.Password) {
		httpx.ErrorCode(w, http.StatusUnauthorized, "Invalid username or password", "INVALID_CREDENTIALS")
		return
	}
	u.IsAdmin = isAdmin != 0

	if sess := sessionx.FromContext(r.Context()); sess != nil {
		sess.Regenerate()
		sess.Set(sessionUserKey, u.ID)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": u})
}

func (s *Service) handleLogout(w http.ResponseWriter, r *http.Request) {
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		sess.Destroy()
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Service) handleMe(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": u})
}

func (s *Service) getUserByID(ctx context.Context, id int64) (User, error) {
	var u User
	var isAdmin int
	err := s.db.R.QueryRowContext(ctx,
		`SELECT id, username, email, is_admin, created_at FROM users WHERE id = ?`, id,
	).Scan(&u.ID, &u.Username, &u.Email, &isAdmin, &u.CreatedAt)
	u.IsAdmin = isAdmin != 0
	return u, err
}
