package admin

import (
	"crypto/rand"
	"encoding/json"
	"math/big"
	"net/http"
	"strconv"
	"strings"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/passhash"
	"github.com/NeoLabs-Systems/neolabs-go/pwpolicy"
)

// Service provides server-admin endpoints (user management, server settings, audit overview).
type Service struct {
	db      *dbx.DB
	authSvc *auth.Service
	version string
}

// New creates an admin Service.
func New(db *dbx.DB, authSvc *auth.Service, version string) *Service {
	return &Service{db: db, authSvc: authSvc, version: version}
}

// Register mounts admin routes behind RequireAdmin.
func (s *Service) Register(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/admin/overview", s.authSvc.RequireAdmin(s.handleOverview))
	mux.HandleFunc("GET /api/admin/users", s.authSvc.RequireAdmin(s.handleListUsers))
	mux.HandleFunc("POST /api/admin/users", s.authSvc.RequireAdmin(s.handleCreateUser))
	mux.HandleFunc("PUT /api/admin/users/{id}", s.authSvc.RequireAdmin(s.handleUpdateUser))
	mux.HandleFunc("POST /api/admin/users/{id}/reset-password", s.authSvc.RequireAdmin(s.handleResetPassword))
	mux.HandleFunc("DELETE /api/admin/users/{id}", s.authSvc.RequireAdmin(s.handleDeleteUser))
	mux.HandleFunc("PUT /api/admin/settings", s.authSvc.RequireAdmin(s.handleUpdateSettings))
}

func (s *Service) handleOverview(w http.ResponseWriter, r *http.Request) {
	var userCount, hostCount, snippetCount int
	_ = s.db.R.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM users`).Scan(&userCount)
	_ = s.db.R.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM hosts`).Scan(&hostCount)
	_ = s.db.R.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM snippets`).Scan(&snippetCount)

	rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT a.id, u.username, a.action, a.remote_addr, a.details, a.created_at
		 FROM audit_logs a
		 LEFT JOIN users u ON u.id = a.user_id
		 ORDER BY a.id DESC LIMIT 25`,
	)
	logs := make([]map[string]any, 0)
	if err == nil {
		defer rows.Close()
		for rows.Next() {
			var id int64
			var username, action, remoteAddr, details, createdAt string
			if rows.Scan(&id, &username, &action, &remoteAddr, &details, &createdAt) == nil {
				logs = append(logs, map[string]any{
					"id":         id,
					"username":   username,
					"action":     action,
					"remoteAddr": remoteAddr,
					"details":    details,
					"createdAt":  createdAt,
				})
			}
		}
	}

	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"version":           s.version,
		"userCount":         userCount,
		"hostCount":         hostCount,
		"snippetCount":      snippetCount,
		"allowRegistration": s.authSvc.AllowRegistration(r.Context()),
		"auditLogs":         logs,
	})
}

func (s *Service) handleListUsers(w http.ResponseWriter, r *http.Request) {
	rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT id, username, display_name, email, is_admin, totp_enabled, disabled, must_change_password, created_at FROM users ORDER BY id ASC`,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load users")
		return
	}
	defer rows.Close()

	users := make([]auth.User, 0)
	for rows.Next() {
		var u auth.User
		var isAdmin, totpEnabled, disabled, mustChange int
		if err := rows.Scan(&u.ID, &u.Username, &u.DisplayName, &u.Email, &isAdmin, &totpEnabled, &disabled, &mustChange, &u.CreatedAt); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode users")
			return
		}
		u.IsAdmin = isAdmin != 0
		u.TotpEnabled = totpEnabled != 0
		u.Disabled = disabled != 0
		u.MustChangePassword = mustChange != 0
		users = append(users, u)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"users": users})
}

func (s *Service) handleCreateUser(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Username string `json:"username"`
		Email    string `json:"email"`
		Password string `json:"password"`
		IsAdmin  bool   `json:"isAdmin"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Username = strings.TrimSpace(body.Username)
	body.Email = strings.TrimSpace(body.Email)
	if len(body.Username) < 2 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Username (>=2 chars) required", "BAD_REQUEST")
		return
	}
	strength := pwpolicy.Evaluate(body.Password, pwpolicy.Context{
		Username: body.Username,
		Email:    body.Email,
		AppName:  "neoaccess",
	})
	if !strength.IsAcceptable {
		msg := "Password does not meet security requirements"
		if len(strength.Feedback) > 0 {
			msg = strength.Feedback[0]
		}
		httpx.ErrorCode(w, http.StatusBadRequest, msg, "WEAK_PASSWORD")
		return
	}
	hash, err := passhash.Hash(body.Password, passhash.DefaultCost)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to hash password")
		return
	}
	isAdmin := 0
	if body.IsAdmin {
		isAdmin = 1
	}
	res, err := s.db.W.ExecContext(r.Context(),
		`INSERT INTO users (username, email, password_hash, is_admin, must_change_password) VALUES (?, ?, ?, ?, 1)`,
		body.Username, body.Email, hash, isAdmin,
	)
	if err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "unique") {
			httpx.ErrorCode(w, http.StatusConflict, "Username already exists", "USERNAME_TAKEN")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "Failed to create user")
		return
	}
	id, _ := res.LastInsertId()
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"id": id})
}

func generateTempPassword(length int) (string, error) {
	const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%&*"
	b := make([]byte, length)
	for i := range b {
		n, err := rand.Int(rand.Reader, big.NewInt(int64(len(alphabet))))
		if err != nil {
			return "", err
		}
		b[i] = alphabet[n.Int64()]
	}
	return string(b), nil
}

func (s *Service) handleResetPassword(w http.ResponseWriter, r *http.Request) {
	actor, _ := auth.UserFromContext(r.Context())
	targetID, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || targetID <= 0 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid user id", "BAD_REQUEST")
		return
	}
	if targetID == actor.ID {
		httpx.ErrorCode(w, http.StatusBadRequest, "Use Settings > Sign-in & security to change your own password", "SELF_RESET")
		return
	}
	temp, err := generateTempPassword(16)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to generate temporary password")
		return
	}
	hash, err := passhash.Hash(temp, passhash.DefaultCost)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to hash temporary password")
		return
	}
	res, err := s.db.W.ExecContext(r.Context(),
		`UPDATE users SET password_hash = ?, must_change_password = 1 WHERE id = ?`,
		hash, targetID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to reset password")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "User not found", "NOT_FOUND")
		return
	}
	if err := s.authSvc.RevokeSessions(r.Context(), targetID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Password reset, but existing sessions could not be signed out")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"temporaryPassword": temp,
	})
}

func (s *Service) handleUpdateUser(w http.ResponseWriter, r *http.Request) {
	actor, _ := auth.UserFromContext(r.Context())
	targetID, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || targetID <= 0 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid user id", "BAD_REQUEST")
		return
	}

	var body struct {
		IsAdmin  *bool   `json:"isAdmin"`
		Disabled *bool   `json:"disabled"`
		Password *string `json:"password"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}

	if targetID == actor.ID && ((body.Disabled != nil && *body.Disabled) || (body.IsAdmin != nil && !*body.IsAdmin)) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Cannot demote or disable your own admin account", "SELF_LOCKOUT")
		return
	}

	if (body.Disabled != nil && *body.Disabled) || (body.IsAdmin != nil && !*body.IsAdmin) {
		var otherAdmins int
		_ = s.db.R.QueryRowContext(r.Context(),
			`SELECT COUNT(*) FROM users WHERE is_admin = 1 AND disabled = 0 AND id != ?`, targetID,
		).Scan(&otherAdmins)
		if otherAdmins == 0 {
			httpx.ErrorCode(w, http.StatusBadRequest, "Cannot remove or disable the last active administrator", "LAST_ADMIN")
			return
		}
	}

	var newHash string
	if body.Password != nil && *body.Password != "" {
		var username, email string
		if err := s.db.R.QueryRowContext(r.Context(), `SELECT username, email FROM users WHERE id = ?`, targetID).Scan(&username, &email); err != nil {
			httpx.ErrorCode(w, http.StatusNotFound, "User not found", "NOT_FOUND")
			return
		}
		strength := pwpolicy.Evaluate(*body.Password, pwpolicy.Context{Username: username, Email: email, AppName: "neoaccess"})
		if !strength.IsAcceptable {
			msg := "Password does not meet security requirements"
			if len(strength.Feedback) > 0 {
				msg = strength.Feedback[0]
			}
			httpx.ErrorCode(w, http.StatusBadRequest, msg, "WEAK_PASSWORD")
			return
		}
		if newHash, err = passhash.Hash(*body.Password, passhash.DefaultCost); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to hash password")
			return
		}
	}

	if body.IsAdmin != nil {
		v := 0
		if *body.IsAdmin {
			v = 1
		}
		if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET is_admin = ? WHERE id = ?`, v, targetID); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to update user")
			return
		}
	}
	if body.Disabled != nil {
		v := 0
		if *body.Disabled {
			v = 1
		}
		if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET disabled = ? WHERE id = ?`, v, targetID); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to update user")
			return
		}
	}
	if newHash != "" {
		if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET password_hash = ? WHERE id = ?`, newHash, targetID); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to update password")
			return
		}
	}
	if targetID != actor.ID && (newHash != "" || (body.Disabled != nil && *body.Disabled)) {
		if err := s.authSvc.RevokeSessions(r.Context(), targetID); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "User updated, but existing sessions could not be signed out")
			return
		}
	}

	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Service) handleDeleteUser(w http.ResponseWriter, r *http.Request) {
	actor, _ := auth.UserFromContext(r.Context())
	targetID, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || targetID <= 0 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid user id", "BAD_REQUEST")
		return
	}
	if targetID == actor.ID {
		httpx.ErrorCode(w, http.StatusBadRequest, "Cannot delete your own account", "SELF_DELETE")
		return
	}
	var otherAdmins int
	_ = s.db.R.QueryRowContext(r.Context(),
		`SELECT COUNT(*) FROM users WHERE is_admin = 1 AND disabled = 0 AND id != ?`, targetID,
	).Scan(&otherAdmins)
	if otherAdmins == 0 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Cannot delete the last active administrator", "LAST_ADMIN")
		return
	}
	res, err := s.db.W.ExecContext(r.Context(), `DELETE FROM users WHERE id = ?`, targetID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete user")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "User not found", "NOT_FOUND")
		return
	}
	_ = s.authSvc.RevokeSessions(r.Context(), targetID)
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Service) handleUpdateSettings(w http.ResponseWriter, r *http.Request) {
	var body struct {
		AllowRegistration *bool `json:"allowRegistration"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	if body.AllowRegistration != nil {
		v := "false"
		if *body.AllowRegistration {
			v = "true"
		}
		_, err := s.db.W.ExecContext(r.Context(),
			`INSERT INTO app_settings (key, value) VALUES ('allow_registration', ?)
			 ON CONFLICT(key) DO UPDATE SET value = excluded.value`,
			v,
		)
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to save settings")
			return
		}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"allowRegistration": s.authSvc.AllowRegistration(r.Context()),
	})
}
