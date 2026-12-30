package auth

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/lockout"
	"github.com/NeoLabs-Systems/neolabs-go/passhash"
	"github.com/NeoLabs-Systems/neolabs-go/pwpolicy"
	"github.com/NeoLabs-Systems/neolabs-go/qrlogin"
	"github.com/NeoLabs-Systems/neolabs-go/ratelimit"
	"github.com/NeoLabs-Systems/neolabs-go/secretbox"
	"github.com/NeoLabs-Systems/neolabs-go/sessionx"
	"github.com/NeoLabs-Systems/neolabs-go/totp"
)

const sessionUserKey = "userId"

// User is the sanitized account representation returned to clients.
type User struct {
	ID                 int64  `json:"id"`
	Username           string `json:"username"`
	DisplayName        string `json:"displayName"`
	Email              string `json:"email"`
	IsAdmin            bool   `json:"isAdmin"`
	TotpEnabled        bool   `json:"totpEnabled"`
	Disabled           bool   `json:"disabled"`
	MustChangePassword bool   `json:"mustChangePassword"`
	CreatedAt          string `json:"createdAt"`
}

// Service manages local accounts, 2FA (TOTP), passkeys, QR login, and session authentication.
type Service struct {
	db                *dbx.DB
	box               *secretbox.Box
	qrStore           *qrlogin.Store
	sessStore         *sessionx.Store
	lockout           lockout.Store
	allowRegistration bool
	trustProxy        bool
}

// New creates an auth Service.
func New(db *dbx.DB, box *secretbox.Box, allowRegistration bool) *Service {
	return &Service{
		db:                db,
		box:               box,
		qrStore:           &qrlogin.Store{DB: db},
		lockout:           lockout.Store{DB: db.W},
		allowRegistration: allowRegistration,
	}
}

// SetSessionStore attaches the shared sessionx store for active session management.
func (s *Service) SetSessionStore(store *sessionx.Store) {
	s.sessStore = store
}

// SetTrustProxy configures whether X-Forwarded-Proto/Host headers are trusted (for WebAuthn RP origin).
func (s *Service) SetTrustProxy(trust bool) {
	s.trustProxy = trust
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

// AllowRegistration checks runtime DB override first, falling back to config default.
func (s *Service) AllowRegistration(ctx context.Context) bool {
	var val string
	err := s.db.R.QueryRowContext(ctx, `SELECT value FROM app_settings WHERE key = 'allow_registration'`).Scan(&val)
	if err == nil {
		return val == "true" || val == "1"
	}
	return s.allowRegistration
}

// Register mounts auth, 2FA, passkeys, QR login, and account management endpoints on mux.
func (s *Service) Register(mux *http.ServeMux) {
	authLimiter := ratelimit.New(ratelimit.Config{
		Window: 15 * time.Minute,
		Max:    60,
		Key:    s.clientIP,
		Message: map[string]string{
			"error": "Too many authentication attempts. Please try again later.",
			"code":  "RATE_LIMITED",
		},
	})
	limit := func(h http.HandlerFunc) http.HandlerFunc {
		return authLimiter.Middleware(h).ServeHTTP
	}

	mux.HandleFunc("GET /api/auth/status", s.handleStatus)
	mux.HandleFunc("POST /api/auth/register", limit(s.handleRegister))
	mux.HandleFunc("POST /api/auth/login", limit(s.handleLogin))
	mux.HandleFunc("POST /api/auth/forgot-password", limit(s.handleForgotPassword))
	mux.HandleFunc("POST /api/auth/logout", s.handleLogout)
	mux.HandleFunc("GET /api/auth/me", s.RequireAuth(s.handleMe))

	mux.HandleFunc("POST /api/auth/2fa/setup", s.RequireAuth(s.handle2FASetup))
	mux.HandleFunc("POST /api/auth/2fa/enable", s.RequireAuth(s.handle2FAEnable))
	mux.HandleFunc("POST /api/auth/2fa/disable", s.RequireAuth(s.handle2FADisable))

	mux.HandleFunc("POST /api/auth/qr-login/challenge", limit(s.handleQRChallenge))
	mux.HandleFunc("POST /api/auth/qr-login/challenge/{id}/status", s.handleQRStatus)
	mux.HandleFunc("POST /api/auth/qr-login/challenge/{id}/cancel", s.handleQRCancel)
	mux.HandleFunc("POST /api/auth/qr-login/challenge/{id}/claim", s.handleQRClaim)
	mux.HandleFunc("POST /api/account/qr-login/resolve", s.RequireAuth(s.handleQRResolve))
	mux.HandleFunc("POST /api/account/qr-login/approve", s.RequireAuth(s.handleQRApprove))
	mux.HandleFunc("POST /api/account/qr-login/decline", s.RequireAuth(s.handleQRDecline))

	s.registerPasskeyRoutes(mux, authLimiter)
	s.registerAccountRoutes(mux)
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
		if err != nil || u.Disabled {
			if errors.Is(err, sql.ErrNoRows) || u.Disabled {
				if sess := sessionx.FromContext(r.Context()); sess != nil {
					sess.Destroy()
				}
				httpx.ErrorCode(w, http.StatusUnauthorized, "Session expired", "UNAUTHORIZED")
				return
			}
			httpx.Error(w, http.StatusInternalServerError, "Failed to load account")
			return
		}
		if u.MustChangePassword && !passwordChangeAllowed[r.Method+" "+r.URL.Path] {
			httpx.ErrorCode(w, http.StatusForbidden, "Change your temporary password first", "PASSWORD_CHANGE_REQUIRED")
			return
		}
		ctx := context.WithValue(r.Context(), userCtxKey{}, u)
		next(w, r.WithContext(ctx))
	}
}

// RequireAdmin ensures the authenticated user is an administrator.
func (s *Service) RequireAdmin(next http.HandlerFunc) http.HandlerFunc {
	return s.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		u, _ := UserFromContext(r.Context())
		if !u.IsAdmin {
			httpx.ErrorCode(w, http.StatusForbidden, "Administrator access required", "FORBIDDEN")
			return
		}
		next(w, r)
	})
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
		if u, err := s.getUserByID(r.Context(), uid); err == nil && !u.Disabled {
			currentUser = &u
		}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"needsSetup":        count == 0,
		"allowRegistration": count == 0 || s.AllowRegistration(r.Context()),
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

	var count int
	if err := s.db.R.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM users`).Scan(&count); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to check users")
		return
	}
	allowed := s.AllowRegistration(r.Context())
	if count > 0 && !allowed {
		httpx.ErrorCode(w, http.StatusForbidden, "Registration is disabled", "REGISTRATION_DISABLED")
		return
	}

	hash, err := passhash.Hash(body.Password, passhash.DefaultCost)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to secure password")
		return
	}
	// The insert itself decides who is first, so parallel sign-ups during setup
	// cannot both become administrator.
	res, err := s.db.W.ExecContext(r.Context(),
		`INSERT INTO users (username, email, password_hash, is_admin)
		 SELECT ?, ?, ?, NOT EXISTS (SELECT 1 FROM users)
		 WHERE ? OR NOT EXISTS (SELECT 1 FROM users)`,
		body.Username, body.Email, hash, allowed,
	)
	if err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "unique") {
			httpx.ErrorCode(w, http.StatusConflict, "Username already exists", "USERNAME_TAKEN")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "Failed to create account")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusForbidden, "Registration is disabled", "REGISTRATION_DISABLED")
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
		s.recordSessionMeta(r, sess, true)
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"user": u})
}

func (s *Service) handleLogin(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Username string `json:"username"`
		Password string `json:"password"`
		TotpCode string `json:"totpCode"`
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

	lockKey := "login:" + strings.ToLower(body.Username)
	if err := s.lockout.Attempt(r.Context(), lockKey, "login"); err != nil {
		var le *lockout.LockedError
		if errors.As(err, &le) {
			w.Header().Set("Retry-After", strconv.Itoa(le.RetryAfter))
			httpx.ErrorCode(w, le.Status(), le.Error(), le.Code())
			return
		}
	}

	var u User
	var hash, totpSecretEnc string
	var isAdmin, totpEnabled, disabled, mustChange int
	// A username match wins over an email match, so nobody can shadow an account
	// by registering its username as their email address.
	err := s.db.R.QueryRowContext(r.Context(),
		`SELECT id, username, display_name, email, password_hash, is_admin, totp_secret_enc, totp_enabled, disabled, must_change_password, created_at
		 FROM users WHERE username = ? OR (email != '' AND lower(email) = lower(?))
		 ORDER BY username = ? DESC, id LIMIT 1`,
		body.Username, body.Username, body.Username,
	).Scan(&u.ID, &u.Username, &u.DisplayName, &u.Email, &hash, &isAdmin, &totpSecretEnc, &totpEnabled, &disabled, &mustChange, &u.CreatedAt)
	if err != nil {
		hash = dummyHash()
	}
	if valid := passhash.Verify(hash, body.Password); err != nil || !valid {
		httpx.ErrorCode(w, http.StatusUnauthorized, "Invalid username or password", "INVALID_CREDENTIALS")
		return
	}
	if disabled != 0 {
		httpx.ErrorCode(w, http.StatusForbidden, "Account is disabled", "ACCOUNT_DISABLED")
		return
	}
	u.IsAdmin = isAdmin != 0
	u.TotpEnabled = totpEnabled != 0
	u.MustChangePassword = mustChange != 0

	if u.TotpEnabled {
		if strings.TrimSpace(body.TotpCode) == "" {
			// The failure count stays until the code is right too; clearing it here
			// would let a known password reset the limit on guessing codes.
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"requiresTotp": true,
			})
			return
		}
		secret, err := s.box.Open(totpSecretEnc)
		if err != nil || !totp.Verify(secret, body.TotpCode, time.Now()) {
			httpx.ErrorCode(w, http.StatusUnauthorized, "Invalid 2FA code", "INVALID_TOTP")
			return
		}
	}

	_ = s.lockout.Clear(r.Context(), lockKey, "login")
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		sess.Regenerate()
		sess.Set(sessionUserKey, u.ID)
		s.recordSessionMeta(r, sess, true)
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

func (s *Service) handle2FASetup(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	if u.TotpEnabled {
		// Setup replaces the secret and switches 2FA off until it is confirmed.
		httpx.ErrorCode(w, http.StatusConflict, "Disable 2FA with a current code before setting it up again", "TOTP_ALREADY_ENABLED")
		return
	}
	var body struct {
		Password string `json:"password"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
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
	if err := s.db.R.QueryRowContext(r.Context(), `SELECT password_hash FROM users WHERE id = ?`, u.ID).Scan(&hash); err != nil || !passhash.Verify(hash, body.Password) {
		httpx.ErrorCode(w, http.StatusUnauthorized, "Invalid password", "INVALID_CREDENTIALS")
		return
	}
	_ = s.lockout.Clear(r.Context(), confirmKey, "password")
	secret, err := totp.GenerateSecret()
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to generate 2FA secret")
		return
	}
	sealed, err := s.box.Seal(secret)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to seal 2FA secret")
		return
	}
	if _, err := s.db.W.ExecContext(r.Context(),
		`UPDATE users SET totp_secret_enc = ?, totp_enabled = 0 WHERE id = ?`,
		sealed, u.ID,
	); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to store 2FA secret")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"secret":     secret,
		"otpauthUri": totp.URI("NeoAccess", u.Username, secret),
	})
}

func (s *Service) handle2FAEnable(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		Code string `json:"code"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	var sealed string
	if err := s.db.R.QueryRowContext(r.Context(), `SELECT totp_secret_enc FROM users WHERE id = ?`, u.ID).Scan(&sealed); err != nil || sealed == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Start 2FA setup first", "TOTP_NOT_INITIALIZED")
		return
	}
	secret, err := s.box.Open(sealed)
	if err != nil || !totp.Verify(secret, body.Code, time.Now()) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid 6-digit authenticator code", "INVALID_TOTP")
		return
	}
	if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET totp_enabled = 1 WHERE id = ?`, u.ID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to enable 2FA")
		return
	}
	updated, _ := s.getUserByID(r.Context(), u.ID)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": updated})
}

func (s *Service) handle2FADisable(w http.ResponseWriter, r *http.Request) {
	u, _ := UserFromContext(r.Context())
	var body struct {
		Password string `json:"password"`
		Code     string `json:"code"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	if !s.verifySensitiveIdentity(r.Context(), w, u, body.Password, body.Code) {
		return
	}
	if _, err := s.db.W.ExecContext(r.Context(), `UPDATE users SET totp_enabled = 0, totp_secret_enc = '' WHERE id = ?`, u.ID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to disable 2FA")
		return
	}
	updated, _ := s.getUserByID(r.Context(), u.ID)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": updated})
}

func (s *Service) handleForgotPassword(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Account string `json:"account"`
	}
	_ = json.NewDecoder(http.MaxBytesReader(w, r.Body, 8<<10)).Decode(&body)
	// Always return a constant response so account existence is never leaked.
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"ok":      true,
		"message": "If an administrator has enabled password resets for this server, contact your server administrator to issue a temporary password.",
	})
}

func (s *Service) getUserByID(ctx context.Context, id int64) (User, error) {
	var u User
	var isAdmin, totpEnabled, disabled, mustChange int
	err := s.db.R.QueryRowContext(ctx,
		`SELECT id, username, display_name, email, is_admin, totp_enabled, disabled, must_change_password, created_at FROM users WHERE id = ?`, id,
	).Scan(&u.ID, &u.Username, &u.DisplayName, &u.Email, &isAdmin, &totpEnabled, &disabled, &mustChange, &u.CreatedAt)
	u.IsAdmin = isAdmin != 0
	u.TotpEnabled = totpEnabled != 0
	u.Disabled = disabled != 0
	u.MustChangePassword = mustChange != 0
	return u, err
}
