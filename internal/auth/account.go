package auth

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/lockout"
	"github.com/NeoLabs-Systems/neolabs-go/passhash"
	"github.com/NeoLabs-Systems/neolabs-go/pwpolicy"
	"github.com/NeoLabs-Systems/neolabs-go/sessionx"
	"github.com/NeoLabs-Systems/neolabs-go/totp"
)

func (s *Service) registerAccountRoutes(mux *http.ServeMux) {
	mux.HandleFunc("PUT /api/account/profile", s.RequireAuth(s.handleUpdateProfile))
	mux.HandleFunc("PUT /api/account/email", s.RequireAuth(s.handleUpdateEmail))
	mux.HandleFunc("PUT /api/account/password", s.RequireAuth(s.handleChangePassword))
	mux.HandleFunc("GET /api/account/sessions", s.RequireAuth(s.handleListSessions))
	mux.HandleFunc("DELETE /api/account/sessions/{id}", s.RequireAuth(s.handleRevokeSession))
	mux.HandleFunc("POST /api/account/sessions/revoke-all", s.RequireAuth(s.handleRevokeAllSessions))
	mux.HandleFunc("POST /api/account/export", s.RequireAuth(s.handleExportAccount))
	mux.HandleFunc("POST /api/account/delete", s.RequireAuth(s.handleDeleteAccount))
}

func (s *Service) recordSessionMeta(r *http.Request, sess *sessionx.Session, fresh bool) {
	if sess == nil {
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	if fresh || sess.String("createdAt") == "" {
		sess.Set("createdAt", now)
	}
	sess.Set("lastSeenAt", now)
	sess.Set("ipAddress", clientIP(r))
	if ua := strings.TrimSpace(r.UserAgent()); ua != "" {
		if len(ua) > 256 {
			ua = ua[:256]
		}
		sess.Set("userAgent", ua)
	}
}

func clientIP(r *http.Request) string {
	if fwd := strings.TrimSpace(r.Header.Get("X-Forwarded-For")); fwd != "" {
		if parts := strings.Split(fwd, ","); len(parts) > 0 {
			if ip := strings.TrimSpace(parts[0]); ip != "" {
				return ip
			}
		}
	}
	host, _, err := net.SplitHostPort(strings.TrimSpace(r.RemoteAddr))
	if err == nil && host != "" {
		return host
	}
	return strings.TrimSpace(r.RemoteAddr)
}

func (s *Service) verifySensitiveIdentity(ctx context.Context, w http.ResponseWriter, u User, password, code string) bool {
	confirmKey := lockout.ConfirmKey(strconv.FormatInt(u.ID, 10))
	if err := s.lockout.Attempt(ctx, confirmKey, "password"); err != nil {
		var le *lockout.LockedError
		if errors.As(err, &le) {
			w.Header().Set("Retry-After", strconv.Itoa(le.RetryAfter))
			httpx.ErrorCode(w, le.Status(), le.Error(), le.Code())
			return false
		}
	}
	var hash, totpSecretEnc string
	var totpEnabled int
	err := s.db.R.QueryRowContext(ctx,
		`SELECT password_hash, totp_secret_enc, totp_enabled FROM users WHERE id = ?`, u.ID,
	).Scan(&hash, &totpSecretEnc, &totpEnabled)
	if err != nil || !passhash.Verify(hash, password) {
		httpx.ErrorCode(w, http.StatusUnauthorized, "Invalid current password", "INVALID_CREDENTIALS")
		return false
	}
	if totpEnabled != 0 {
		trimmed := strings.TrimSpace(code)
		if trimmed == "" {
			httpx.ErrorCode(w, http.StatusUnauthorized, "2FA code is required", "TOTP_REQUIRED")
			return false
		}
		secret, err := s.box.Open(totpSecretEnc)
		if err != nil || !totp.Verify(secret, trimmed, time.Now()) {
			httpx.ErrorCode(w, http.StatusUnauthorized, "Invalid 2FA code", "INVALID_TOTP")
			return false
		}
	}
	_ = s.lockout.Clear(ctx, confirmKey, "password")
	return true
}

func (s *Service) handleUpdateProfile(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		DisplayName string `json:"displayName"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	name := strings.TrimSpace(body.DisplayName)
	if len([]rune(name)) > 64 {
		httpx.ErrorCode(w, http.StatusBadRequest, "Display name must be 64 characters or fewer", "INVALID_DISPLAY_NAME")
		return
	}
	if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET display_name = ? WHERE id = ?`, name, u.ID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update display name")
		return
	}
	updated, _ := s.getUserByID(r.Context(), u.ID)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": updated})
}

func (s *Service) handleUpdateEmail(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		Email           string `json:"email"`
		CurrentPassword string `json:"currentPassword"`
		Code            string `json:"code"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	email := strings.TrimSpace(body.Email)
	if email != "" && (!strings.Contains(email, "@") || len(email) > 254) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Please enter a valid email address", "INVALID_EMAIL")
		return
	}
	if !s.verifySensitiveIdentity(r.Context(), w, u, body.CurrentPassword, body.Code) {
		return
	}
	if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET email = ? WHERE id = ?`, email, u.ID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update email")
		return
	}
	updated, _ := s.getUserByID(r.Context(), u.ID)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": updated})
}

func (s *Service) handleChangePassword(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		CurrentPassword string `json:"currentPassword"`
		NewPassword     string `json:"newPassword"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	strength := pwpolicy.Evaluate(body.NewPassword, pwpolicy.Context{
		Username: u.Username,
		Email:    u.Email,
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
	confirmKey := lockout.ConfirmKey(strconv.FormatInt(u.ID, 10))
	if err := s.lockout.Attempt(r.Context(), confirmKey, "password"); err != nil {
		var le *lockout.LockedError
		if errors.As(err, &le) {
			w.Header().Set("Retry-After", strconv.Itoa(le.RetryAfter))
			httpx.ErrorCode(w, le.Status(), le.Error(), le.Code())
			return
		}
	}
	var hash string
	if err := s.db.R.QueryRowContext(r.Context(), `SELECT password_hash FROM users WHERE id = ?`, u.ID).Scan(&hash); err != nil || !passhash.Verify(hash, body.CurrentPassword) {
		httpx.ErrorCode(w, http.StatusUnauthorized, "Invalid current password", "INVALID_CREDENTIALS")
		return
	}
	_ = s.lockout.Clear(r.Context(), confirmKey, "password")

	newHash, err := passhash.Hash(body.NewPassword, passhash.DefaultCost)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to secure new password")
		return
	}
	if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET password_hash = ?, must_change_password = 0 WHERE id = ?`, newHash, u.ID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update password")
		return
	}
	// Revoke other sessions while keeping the current one signed in.
	if s.sessStore != nil {
		currentSID := ""
		if sess := sessionx.FromContext(r.Context()); sess != nil {
			currentSID = sess.ID()
		}
		if rows, err := s.sessStore.ForUser(r.Context(), strconv.FormatInt(u.ID, 10)); err == nil {
			for _, row := range rows {
				if row.SID != currentSID {
					_ = s.sessStore.Destroy(r.Context(), row.SID)
				}
			}
		}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Service) listSessionsPayload(ctx context.Context, userID int64, currentSID string) ([]map[string]any, error) {
	if s.sessStore == nil {
		return []map[string]any{}, nil
	}
	rows, err := s.sessStore.ForUser(ctx, strconv.FormatInt(userID, 10))
	if err != nil {
		return nil, err
	}
	out := make([]map[string]any, 0, len(rows))
	for _, row := range rows {
		str := func(k string) string {
			if v, ok := row.Data[k].(string); ok {
				return v
			}
			return ""
		}
		out = append(out, map[string]any{
			"id":         row.SID,
			"current":    row.SID == currentSID,
			"ipAddress":  str("ipAddress"),
			"userAgent":  str("userAgent"),
			"createdAt":  str("createdAt"),
			"lastSeenAt": str("lastSeenAt"),
			"expiresAt":  row.Expire.UTC().Format(time.RFC3339),
		})
	}
	return out, nil
}

func (s *Service) handleListSessions(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	currentSID := ""
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		currentSID = sess.ID()
	}
	list, err := s.listSessionsPayload(r.Context(), u.ID, currentSID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load active sessions")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"sessions": list})
}

func (s *Service) handleRevokeSession(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	targetID := strings.TrimSpace(r.PathValue("id"))
	if targetID == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Session id is required", "BAD_REQUEST")
		return
	}
	currentSID := ""
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		currentSID = sess.ID()
	}
	if s.sessStore != nil {
		rows, err := s.sessStore.ForUser(r.Context(), strconv.FormatInt(u.ID, 10))
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to verify session")
			return
		}
		owned := false
		for _, row := range rows {
			if row.SID == targetID {
				owned = true
				break
			}
		}
		if !owned {
			httpx.ErrorCode(w, http.StatusNotFound, "Session not found", "NOT_FOUND")
			return
		}
		if err := s.sessStore.Destroy(r.Context(), targetID); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to revoke session")
			return
		}
	}
	list, _ := s.listSessionsPayload(r.Context(), u.ID, currentSID)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"sessions": list})
}

func (s *Service) handleRevokeAllSessions(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	currentSID := ""
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		currentSID = sess.ID()
	}
	if s.sessStore != nil {
		rows, err := s.sessStore.ForUser(r.Context(), strconv.FormatInt(u.ID, 10))
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to list sessions")
			return
		}
		for _, row := range rows {
			if row.SID != currentSID {
				_ = s.sessStore.Destroy(r.Context(), row.SID)
			}
		}
	}
	list, _ := s.listSessionsPayload(r.Context(), u.ID, currentSID)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"sessions": list})
}

func (s *Service) handleExportAccount(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		CurrentPassword string `json:"currentPassword"`
		Code            string `json:"code"`
	}
	_ = json.NewDecoder(r.Body).Decode(&body)
	if !s.verifySensitiveIdentity(r.Context(), w, u, body.CurrentPassword, body.Code) {
		return
	}

	// Collect sanitized user-owned data (never exporting plaintext secrets or password hashes).
	hostsOut := []map[string]any{}
	if rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT id, name, protocol, hostname, port, username, tags, notes, created_at FROM hosts WHERE user_id = ? ORDER BY name`, u.ID,
	); err == nil {
		defer rows.Close()
		for rows.Next() {
			var id, name, proto, hostname, username, tags, notes, createdAt string
			var port int
			if rows.Scan(&id, &name, &proto, &hostname, &port, &username, &tags, &notes, &createdAt) == nil {
				hostsOut = append(hostsOut, map[string]any{
					"id": id, "name": name, "protocol": proto, "hostname": hostname,
					"port": port, "username": username, "tags": tags, "notes": notes, "createdAt": createdAt,
				})
			}
		}
	}

	snippetsOut := []map[string]any{}
	if rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT id, name, command, description, category, created_at FROM snippets WHERE user_id = ? ORDER BY name`, u.ID,
	); err == nil {
		defer rows.Close()
		for rows.Next() {
			var id, name, command, desc, cat, createdAt string
			if rows.Scan(&id, &name, &command, &desc, &cat, &createdAt) == nil {
				snippetsOut = append(snippetsOut, map[string]any{
					"id": id, "name": name, "command": command, "description": desc, "category": cat, "createdAt": createdAt,
				})
			}
		}
	}

	payload := map[string]any{
		"exportedAt": time.Now().UTC().Format(time.RFC3339),
		"product":    "NeoAccess",
		"account":    u,
		"hosts":      hostsOut,
		"snippets":   snippetsOut,
	}
	raw, err := json.MarshalIndent(payload, "", "  ")
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to build export")
		return
	}
	filename := fmt.Sprintf("neoaccess-export-%s.json", u.Username)
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Content-Disposition", fmt.Sprintf(`attachment; filename="%s"`, filename))
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(raw)
}

func (s *Service) handleDeleteAccount(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		CurrentPassword string `json:"currentPassword"`
		Code            string `json:"code"`
		ConfirmUsername string `json:"confirmUsername"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	if strings.TrimSpace(body.ConfirmUsername) != u.Username {
		httpx.ErrorCode(w, http.StatusBadRequest, "Username confirmation does not match", "CONFIRMATION_MISMATCH")
		return
	}
	if !s.verifySensitiveIdentity(r.Context(), w, u, body.CurrentPassword, body.Code) {
		return
	}
	if u.IsAdmin {
		var otherAdmins int
		if err := s.db.R.QueryRowContext(r.Context(),
			`SELECT COUNT(*) FROM users WHERE is_admin = 1 AND disabled = 0 AND id != ?`, u.ID,
		).Scan(&otherAdmins); err == nil && otherAdmins == 0 {
			httpx.ErrorCode(w, http.StatusConflict, "Cannot delete the last active administrator account", "LAST_ADMIN")
			return
		}
	}
	if s.sessStore != nil {
		_ = s.sessStore.DestroyForUser(r.Context(), strconv.FormatInt(u.ID, 10))
	}
	if _, err := s.db.W.ExecContext(r.Context(), `DELETE FROM users WHERE id = ?`, u.ID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete account")
		return
	}
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		sess.Destroy()
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}
