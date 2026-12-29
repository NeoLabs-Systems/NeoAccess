package auth

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/ratelimit"
	"github.com/NeoLabs-Systems/neolabs-go/sessionx"
	"github.com/NeoLabs-Systems/neolabs-go/webauthnx"
)

const (
	sessWebAuthnRegKey   = "webauthn_reg"
	sessWebAuthnLoginKey = "webauthn_login"
)

func (s *Service) webauthnService() *webauthnx.Service {
	return &webauthnx.Service{
		RPName:     "NeoAccess",
		TrustProxy: s.trustProxy,
		Store:      &passkeyStore{s: s},
		Accounts:   &passkeyAccounts{s: s},
	}
}

func (s *Service) registerPasskeyRoutes(mux *http.ServeMux, authLimiter *ratelimit.Limiter) {
	limit := func(h http.HandlerFunc) http.HandlerFunc {
		if authLimiter == nil {
			return h
		}
		return authLimiter.Middleware(h).ServeHTTP
	}
	mux.HandleFunc("GET /api/auth/passkeys", s.RequireAuth(s.handlePasskeyList))
	mux.HandleFunc("POST /api/auth/passkeys/register/begin", s.RequireAuth(s.handlePasskeyRegisterBegin))
	mux.HandleFunc("POST /api/auth/passkeys/register/finish", s.RequireAuth(s.handlePasskeyRegisterFinish))
	mux.HandleFunc("PATCH /api/auth/passkeys/{id}", s.RequireAuth(s.handlePasskeyRename))
	mux.HandleFunc("DELETE /api/auth/passkeys/{id}", s.RequireAuth(s.handlePasskeyDelete))

	mux.HandleFunc("POST /api/auth/passkeys/login/begin", limit(s.handlePasskeyLoginBegin))
	mux.HandleFunc("POST /api/auth/passkeys/login/finish", limit(s.handlePasskeyLoginFinish))
}

func writeWebAuthnError(w http.ResponseWriter, err error) {
	var we *webauthnx.Error
	if errors.As(err, &we) {
		httpx.ErrorCode(w, we.Status, we.Message, we.Code)
		return
	}
	httpx.Error(w, http.StatusInternalServerError, "Passkey operation failed")
}

func savePendingInSession(sess *sessionx.Session, key string, p *webauthnx.Pending) {
	if sess == nil {
		return
	}
	if p == nil {
		sess.Delete(key)
		return
	}
	raw, err := json.Marshal(p)
	if err == nil {
		sess.Set(key, string(raw))
	}
}

func loadPendingFromSession(sess *sessionx.Session, key string) *webauthnx.Pending {
	if sess == nil {
		return nil
	}
	raw := sess.String(key)
	if raw == "" {
		return nil
	}
	var p webauthnx.Pending
	if json.Unmarshal([]byte(raw), &p) != nil {
		return nil
	}
	return &p
}

func (s *Service) handlePasskeyList(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	items, err := s.webauthnService().List(r.Context(), strconv.FormatInt(u.ID, 10))
	if err != nil {
		writeWebAuthnError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"passkeys": items})
}

func (s *Service) handlePasskeyRegisterBegin(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	opts, pending, err := s.webauthnService().BeginRegistration(r.Context(), r, strconv.FormatInt(u.ID, 10))
	if err != nil {
		writeWebAuthnError(w, err)
		return
	}
	savePendingInSession(sessionx.FromContext(r.Context()), sessWebAuthnRegKey, pending)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"options": opts})
}

func (s *Service) handlePasskeyRegisterFinish(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		Response json.RawMessage `json:"response"`
		Label    string          `json:"label"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 128<<10)).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid request body")
		return
	}
	sess := sessionx.FromContext(r.Context())
	pending := loadPendingFromSession(sess, sessWebAuthnRegKey)
	savePendingInSession(sess, sessWebAuthnRegKey, nil)
	if err := s.webauthnService().CompleteRegistration(r.Context(), r, strconv.FormatInt(u.ID, 10), body.Response, body.Label, pending); err != nil {
		writeWebAuthnError(w, err)
		return
	}
	items, _ := s.webauthnService().List(r.Context(), strconv.FormatInt(u.ID, 10))
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"passkeys": items})
}

func (s *Service) handlePasskeyRename(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	rowID, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || rowID <= 0 {
		httpx.Error(w, http.StatusBadRequest, "Invalid passkey id")
		return
	}
	var body struct {
		Label string `json:"label"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 8<<10)).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid request body")
		return
	}
	items, err := s.webauthnService().Rename(r.Context(), strconv.FormatInt(u.ID, 10), rowID, body.Label)
	if err != nil {
		writeWebAuthnError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"passkeys": items})
}

func (s *Service) handlePasskeyDelete(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	rowID, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || rowID <= 0 {
		httpx.Error(w, http.StatusBadRequest, "Invalid passkey id")
		return
	}
	items, err := s.webauthnService().Delete(r.Context(), strconv.FormatInt(u.ID, 10), rowID)
	if err != nil {
		writeWebAuthnError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"passkeys": items})
}

func (s *Service) handlePasskeyLoginBegin(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Username string `json:"username"`
	}
	_ = json.NewDecoder(http.MaxBytesReader(w, r.Body, 8<<10)).Decode(&body)
	opts, pending, err := s.webauthnService().BeginLogin(r.Context(), r, strings.TrimSpace(body.Username))
	if err != nil {
		writeWebAuthnError(w, err)
		return
	}
	savePendingInSession(sessionx.FromContext(r.Context()), sessWebAuthnLoginKey, pending)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"options": opts})
}

func (s *Service) handlePasskeyLoginFinish(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Response json.RawMessage `json:"response"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 128<<10)).Decode(&body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Invalid request body")
		return
	}
	sess := sessionx.FromContext(r.Context())
	pending := loadPendingFromSession(sess, sessWebAuthnLoginKey)
	savePendingInSession(sess, sessWebAuthnLoginKey, nil)
	res, err := s.webauthnService().CompleteLogin(r.Context(), r, body.Response, pending)
	if err != nil {
		writeWebAuthnError(w, err)
		return
	}
	uid, err := strconv.ParseInt(res.UserID, 10, 64)
	if err != nil || uid <= 0 {
		httpx.Error(w, http.StatusUnauthorized, "Account not found")
		return
	}
	u, err := s.getUserByID(r.Context(), uid)
	if err != nil || u.Disabled {
		httpx.Error(w, http.StatusUnauthorized, "Account unavailable")
		return
	}
	if sess != nil {
		sess.Regenerate()
		sess.Set(sessionUserKey, u.ID)
		s.recordSessionMeta(r, sess, true)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": u})
}

// --- webauthnx.Store & webauthnx.Accounts SQLite adapters ---

type passkeyStore struct{ s *Service }

func (p *passkeyStore) scanRows(rows *sql.Rows) ([]webauthnx.Credential, error) {
	out := make([]webauthnx.Credential, 0)
	for rows.Next() {
		var c webauthnx.Credential
		var uid int64
		var transportsJSON string
		var backedUp, uv int
		if err := rows.Scan(
			&c.RowID, &uid, &c.CredentialID, &c.PublicKey, &c.Counter, &c.RPID,
			&transportsJSON, &c.DeviceType, &backedUp, &uv, &c.Label, &c.CreatedAt, &c.LastUsedAt,
		); err != nil {
			return nil, err
		}
		c.UserID = strconv.FormatInt(uid, 10)
		_ = json.Unmarshal([]byte(transportsJSON), &c.Transports)
		c.BackedUp = backedUp != 0
		c.UserVerified = uv != 0
		out = append(out, c)
	}
	return out, rows.Err()
}

func (p *passkeyStore) ListForUser(ctx context.Context, userID string) ([]webauthnx.Credential, error) {
	uid, _ := strconv.ParseInt(userID, 10, 64)
	rows, err := p.s.db.R.QueryContext(ctx,
		`SELECT id, user_id, credential_id, public_key, counter, rp_id, transports_json, device_type, backed_up, user_verified, label, created_at, last_used_at
		 FROM passkeys WHERE user_id = ? ORDER BY id DESC`, uid)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return p.scanRows(rows)
}

func (p *passkeyStore) ForUserAndRP(ctx context.Context, userID, rpID string) ([]webauthnx.Credential, error) {
	uid, _ := strconv.ParseInt(userID, 10, 64)
	rows, err := p.s.db.R.QueryContext(ctx,
		`SELECT id, user_id, credential_id, public_key, counter, rp_id, transports_json, device_type, backed_up, user_verified, label, created_at, last_used_at
		 FROM passkeys WHERE user_id = ? AND rp_id = ? ORDER BY id DESC`, uid, rpID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return p.scanRows(rows)
}

func (p *passkeyStore) CountForRP(ctx context.Context, rpID string) (int, error) {
	var n int
	err := p.s.db.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM passkeys WHERE rp_id = ?`, rpID).Scan(&n)
	return n, err
}

func (p *passkeyStore) FindByCredentialID(ctx context.Context, credentialID, rpID string) (*webauthnx.Credential, error) {
	rows, err := p.s.db.R.QueryContext(ctx,
		`SELECT id, user_id, credential_id, public_key, counter, rp_id, transports_json, device_type, backed_up, user_verified, label, created_at, last_used_at
		 FROM passkeys WHERE credential_id = ? AND rp_id = ? LIMIT 1`, credentialID, rpID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	items, err := p.scanRows(rows)
	if err != nil || len(items) == 0 {
		return nil, err
	}
	return &items[0], nil
}

func (p *passkeyStore) Exists(ctx context.Context, credentialID string) (bool, error) {
	var n int
	err := p.s.db.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM passkeys WHERE credential_id = ?`, credentialID).Scan(&n)
	return n > 0, err
}

func (p *passkeyStore) Insert(ctx context.Context, c webauthnx.Credential) error {
	uid, _ := strconv.ParseInt(c.UserID, 10, 64)
	transportsJSON, _ := json.Marshal(c.Transports)
	bu, uv := 0, 0
	if c.BackedUp {
		bu = 1
	}
	if c.UserVerified {
		uv = 1
	}
	_, err := p.s.db.W.ExecContext(ctx,
		`INSERT INTO passkeys (user_id, credential_id, public_key, counter, rp_id, transports_json, device_type, backed_up, user_verified, label)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		uid, c.CredentialID, c.PublicKey, c.Counter, c.RPID, string(transportsJSON), c.DeviceType, bu, uv, c.Label,
	)
	return err
}

func (p *passkeyStore) UpdateAfterLogin(ctx context.Context, rowID int64, counter uint32, userVerified bool) error {
	uv := 0
	if userVerified {
		uv = 1
	}
	_, err := p.s.db.W.ExecContext(ctx,
		`UPDATE passkeys SET counter = ?, user_verified = ?, last_used_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now') WHERE id = ?`,
		counter, uv, rowID,
	)
	return err
}

func (p *passkeyStore) Rename(ctx context.Context, userID string, rowID int64, label string) (bool, error) {
	uid, _ := strconv.ParseInt(userID, 10, 64)
	res, err := p.s.db.W.ExecContext(ctx, `UPDATE passkeys SET label = ? WHERE id = ? AND user_id = ?`, label, rowID, uid)
	if err != nil {
		return false, err
	}
	n, _ := res.RowsAffected()
	return n > 0, nil
}

func (p *passkeyStore) Delete(ctx context.Context, userID string, rowID int64) (bool, error) {
	uid, _ := strconv.ParseInt(userID, 10, 64)
	res, err := p.s.db.W.ExecContext(ctx, `DELETE FROM passkeys WHERE id = ? AND user_id = ?`, rowID, uid)
	if err != nil {
		return false, err
	}
	n, _ := res.RowsAffected()
	return n > 0, nil
}

type passkeyAccounts struct{ s *Service }

func (a *passkeyAccounts) ByID(ctx context.Context, userID string) (webauthnx.Identity, bool, error) {
	uid, err := strconv.ParseInt(userID, 10, 64)
	if err != nil || uid <= 0 {
		return webauthnx.Identity{}, false, nil
	}
	u, err := a.s.getUserByID(ctx, uid)
	if errors.Is(err, sql.ErrNoRows) || u.Disabled {
		return webauthnx.Identity{}, false, nil
	}
	if err != nil {
		return webauthnx.Identity{}, false, err
	}
	name := u.DisplayName
	if name == "" {
		name = u.Username
	}
	return webauthnx.Identity{
		ID:          strconv.FormatInt(u.ID, 10),
		Username:    u.Username,
		DisplayName: name,
		Email:       u.Email,
	}, true, nil
}

func (a *passkeyAccounts) ForSignIn(ctx context.Context, identifier string) (webauthnx.Identity, bool, error) {
	id := strings.TrimSpace(identifier)
	if id == "" {
		return webauthnx.Identity{}, false, nil
	}
	var uid int64
	var username, displayName, email string
	var disabled int
	err := a.s.db.R.QueryRowContext(ctx,
		`SELECT id, username, display_name, email, disabled FROM users WHERE LOWER(username) = LOWER(?) OR LOWER(email) = LOWER(?) LIMIT 1`,
		id, id,
	).Scan(&uid, &username, &displayName, &email, &disabled)
	if errors.Is(err, sql.ErrNoRows) || disabled != 0 {
		return webauthnx.Identity{}, false, nil
	}
	if err != nil {
		return webauthnx.Identity{}, false, err
	}
	if displayName == "" {
		displayName = username
	}
	return webauthnx.Identity{
		ID:          strconv.FormatInt(uid, 10),
		Username:    username,
		DisplayName: displayName,
		Email:       email,
	}, true, nil
}
