package oauth

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"io"
	"log/slog"
	"mime"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	sshproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/ssh"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/ratelimit"
)

const (
	requestTTL            = 10 * time.Minute
	codeTTL               = 2 * time.Minute
	deviceIntervalSeconds = 5
	userCodeAlphabet      = "BCDFGHJKLMNPQRSTVWXZ"
	maxOAuthBody          = 16 << 10
)

var (
	codeChallengeRe = regexp.MustCompile(`^[A-Za-z0-9_-]{43,128}$`)
	unsafeSchemes   = map[string]bool{
		"javascript": true, "data": true, "file": true,
		"vbscript": true, "blob": true, "about": true,
	}
)

type redirectInfo struct {
	Host   string `json:"host"`
	Secure bool   `json:"secure"`
}

type connectRequest struct {
	id          string
	kind        string // "code" or "device"
	clientID    string
	name        string
	redirectURI string
	redirect    *redirectInfo
	challenge   string
	state       string
	scopes      []string
	expiresAt   time.Time
	status      string // pending, approved, denied

	deviceCodeHash string
	userCode       string

	approvedUserID int64
	approvedScopes []string
	approvedExpiry string
}

type issuedCode struct {
	req       *connectRequest
	expiresAt time.Time
}

// Service implements NeoRouter-compatible OAuth 2.0 (Device Flow + PKCE Code Flow),
// scoped API keys, the external /api/v1 agent API, and /api/docs + /llms.txt.
type Service struct {
	db         *dbx.DB
	authSvc    *auth.Service
	hostsSvc   *hosts.Service
	extReg     *extensions.Registry
	sshGW      *sshproto.Gateway
	trustProxy bool
	log        *slog.Logger

	mu       sync.Mutex
	requests map[string]*connectRequest
	byCode   map[string]string // normalized user_code -> request id
	byDevice map[string]string // device_code hash -> request id
	codes    map[string]*issuedCode
}

// New creates an OAuth + External Agent API service.
func New(
	db *dbx.DB,
	authSvc *auth.Service,
	hostsSvc *hosts.Service,
	extReg *extensions.Registry,
	sshGW *sshproto.Gateway,
	trustProxy bool,
	log *slog.Logger,
) *Service {
	if log == nil {
		log = slog.Default()
	}
	return &Service{
		db:         db,
		authSvc:    authSvc,
		hostsSvc:   hostsSvc,
		extReg:     extReg,
		sshGW:      sshGW,
		trustProxy: trustProxy,
		log:        log,
		requests:   map[string]*connectRequest{},
		byCode:     map[string]string{},
		byDevice:   map[string]string{},
		codes:      map[string]*issuedCode{},
	}
}

func (s *Service) now() time.Time { return time.Now() }

// Register mounts OAuth 2.0, Connected Apps / API Keys, /api/v1/*, and /api/docs + /llms.txt.
func (s *Service) Register(mux *http.ServeMux) {
	limiter := ratelimit.New(ratelimit.Config{
		Window: 15 * time.Minute,
		Max:    120,
		Key:    func(r *http.Request) string { return httpx.ClientIP(r, s.trustProxy) },
		Message: map[string]string{
			"error":             "too_many_requests",
			"error_description": "Too many OAuth requests, try again later.",
		},
	})
	limit := func(h http.HandlerFunc) http.HandlerFunc {
		return limiter.Middleware(h).ServeHTTP
	}

	// OAuth 2.0 Discovery & Flows (matching NeoRouter's exact contract)
	mux.HandleFunc("GET /.well-known/oauth-authorization-server", s.handleMetadata)
	mux.HandleFunc("OPTIONS /.well-known/oauth-authorization-server", s.handlePreflight)
	mux.HandleFunc("GET /oauth/authorize", limit(s.handleAuthorize))
	mux.HandleFunc("POST /oauth/device/code", limit(s.handleDeviceCode))
	mux.HandleFunc("OPTIONS /oauth/device/code", s.handlePreflight)
	mux.HandleFunc("POST /oauth/token", limit(s.handleToken))
	mux.HandleFunc("OPTIONS /oauth/token", s.handlePreflight)

	// Session-authenticated approval & key management (used by Flutter UI)
	mux.HandleFunc("GET /api/oauth/requests/{reference}", s.authSvc.RequireAuth(s.handleDescribeRequest))
	mux.HandleFunc("POST /api/oauth/requests/{reference}/approve", s.authSvc.RequireAuth(s.handleApproveRequest))
	mux.HandleFunc("POST /api/oauth/requests/{reference}/deny", s.authSvc.RequireAuth(s.handleDenyRequest))

	mux.HandleFunc("GET /api/keys", s.authSvc.RequireAuth(s.handleListKeys))
	mux.HandleFunc("POST /api/keys", s.authSvc.RequireAuth(s.handleCreateKey))
	mux.HandleFunc("DELETE /api/keys/{id}", s.authSvc.RequireAuth(s.handleDeleteKey))

	// Human-readable HTML + machine-readable Markdown API & agent docs
	mux.HandleFunc("GET /api/docs", s.handleAPIDocs)
	mux.HandleFunc("GET /api/docs.md", s.handleAPIDocsMarkdown)
	mux.HandleFunc("GET /llms.txt", s.handleAPIDocsMarkdown)
	mux.HandleFunc("GET /api", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/api/docs", http.StatusMovedPermanently)
	})

	// External Agent API (/api/v1/*)
	s.registerAgentAPI(mux)
}

func openCORS(w http.ResponseWriter, r *http.Request) bool {
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization, X-API-Key")
	w.Header().Set("Access-Control-Allow-Methods", "GET,POST,PUT,DELETE,OPTIONS")
	w.Header().Set("Cache-Control", "no-store")
	if r.Method == http.MethodOptions {
		w.WriteHeader(http.StatusNoContent)
		return true
	}
	return false
}

func (s *Service) handlePreflight(w http.ResponseWriter, r *http.Request) { openCORS(w, r) }

func (s *Service) publicOrigin(r *http.Request) string {
	scheme := "http"
	if r.TLS != nil {
		scheme = "https"
	} else if s.trustProxy {
		if proto := strings.TrimSpace(strings.Split(r.Header.Get("X-Forwarded-Proto"), ",")[0]); strings.EqualFold(proto, "https") {
			scheme = "https"
		}
	}
	host := r.Host
	if s.trustProxy {
		if fh := strings.TrimSpace(strings.Split(r.Header.Get("X-Forwarded-Host"), ",")[0]); fh != "" {
			host = fh
		}
	}
	return scheme + "://" + host
}

func (s *Service) pruneLocked() {
	now := s.now()
	for id, req := range s.requests {
		if !req.expiresAt.After(now) {
			if req.userCode != "" {
				delete(s.byCode, normalizeUserCode(req.userCode))
			}
			if req.deviceCodeHash != "" {
				delete(s.byDevice, req.deviceCodeHash)
			}
			delete(s.requests, id)
		}
	}
	for code, ic := range s.codes {
		if !ic.expiresAt.After(now) {
			delete(s.codes, code)
		}
	}
}

func randomHex(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func generateUserCode() string {
	b := make([]byte, 8)
	_, _ = rand.Read(b)
	var out [8]byte
	for i := range out {
		out[i] = userCodeAlphabet[int(b[i])%len(userCodeAlphabet)]
	}
	return string(out[:4]) + "-" + string(out[4:])
}

func normalizeUserCode(raw string) string {
	var b strings.Builder
	for _, r := range strings.ToUpper(strings.TrimSpace(raw)) {
		if (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') {
			b.WriteRune(r)
		}
	}
	return b.String()
}

func readOAuthParams(r *http.Request) (map[string]string, error) {
	raw, err := io.ReadAll(io.LimitReader(r.Body, maxOAuthBody+1))
	if err != nil {
		return nil, err
	}
	out := map[string]string{}
	ct, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if ct == "application/json" {
		var m map[string]any
		if err := json.Unmarshal(raw, &m); err != nil {
			return nil, err
		}
		for k, v := range m {
			if str, ok := v.(string); ok {
				out[k] = str
			}
		}
		return out, nil
	}
	vals, err := url.ParseQuery(string(raw))
	if err != nil {
		return nil, err
	}
	for k, v := range vals {
		if len(v) > 0 {
			out[k] = v[0]
		}
	}
	return out, nil
}

func writeOAuthErr(w http.ResponseWriter, status int, code, desc string) {
	httpx.WriteJSON(w, status, map[string]string{
		"error":             code,
		"error_description": desc,
	})
}

func (s *Service) handleMetadata(w http.ResponseWriter, r *http.Request) {
	if openCORS(w, r) {
		return
	}
	origin := s.publicOrigin(r)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"issuer":                                origin,
		"authorization_endpoint":                origin + "/oauth/authorize",
		"token_endpoint":                        origin + "/oauth/token",
		"device_authorization_endpoint":         origin + "/oauth/device/code",
		"response_types_supported":              []string{"code"},
		"grant_types_supported":                 []string{"authorization_code", "urn:ietf:params:oauth:grant-type:device_code"},
		"code_challenge_methods_supported":      []string{"S256"},
		"token_endpoint_auth_methods_supported": []string{"none"},
		"scopes_supported":                      ValidScopes,
		"api_base_url":                          origin + "/api/v1",
		"docs_url":                              origin + "/api/docs",
	})
}

func (s *Service) handleAuthorize(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	redirectErr := func(msg string) {
		http.Redirect(w, r, "/app/?connect_error="+url.QueryEscape(msg), http.StatusFound)
	}
	if q.Get("response_type") != "code" {
		redirectErr("response_type must be 'code'.")
		return
	}
	clientID := strings.TrimSpace(q.Get("client_id"))
	if clientID == "" || len(clientID) > 200 {
		redirectErr("client_id is required.")
		return
	}
	redirRaw := strings.TrimSpace(q.Get("redirect_uri"))
	u, err := url.Parse(redirRaw)
	if err != nil || u.Scheme == "" || unsafeSchemes[strings.ToLower(u.Scheme)] {
		redirectErr("redirect_uri is invalid.")
		return
	}
	challenge := strings.TrimSpace(q.Get("code_challenge"))
	if q.Get("code_challenge_method") != "S256" || !codeChallengeRe.MatchString(challenge) {
		redirectErr("PKCE S256 code_challenge is required.")
		return
	}
	name := strings.TrimSpace(q.Get("client_name"))
	if name == "" {
		name = clientID
	}
	scopes := normalizeScopes(strings.Fields(q.Get("scope")))

	id := randomHex(18)
	req := &connectRequest{
		id:          id,
		kind:        "code",
		clientID:    clientID,
		name:        name,
		redirectURI: redirRaw,
		redirect:    &redirectInfo{Host: u.Host, Secure: u.Scheme == "https"},
		challenge:   challenge,
		state:       q.Get("state"),
		scopes:      scopes,
		expiresAt:   s.now().Add(requestTTL),
		status:      "pending",
	}

	s.mu.Lock()
	s.pruneLocked()
	s.requests[id] = req
	s.mu.Unlock()

	http.Redirect(w, r, "/app/?connect="+url.QueryEscape(id), http.StatusFound)
}

func (s *Service) handleDeviceCode(w http.ResponseWriter, r *http.Request) {
	if openCORS(w, r) {
		return
	}
	params, err := readOAuthParams(r)
	if err != nil {
		writeOAuthErr(w, http.StatusBadRequest, "invalid_request", "Malformed request body.")
		return
	}
	clientID := strings.TrimSpace(params["client_id"])
	if clientID == "" || len(clientID) > 200 {
		writeOAuthErr(w, http.StatusBadRequest, "invalid_client", "client_id is required.")
		return
	}
	name := strings.TrimSpace(params["client_name"])
	if name == "" {
		name = clientID
	}
	scopes := normalizeScopes(strings.Fields(params["scope"]))

	id := randomHex(18)
	deviceCode := randomHex(24)
	userCode := generateUserCode()
	origin := s.publicOrigin(r)

	req := &connectRequest{
		id:             id,
		kind:           "device",
		clientID:       clientID,
		name:           name,
		scopes:         scopes,
		expiresAt:      s.now().Add(requestTTL),
		status:         "pending",
		deviceCodeHash: hashToken(deviceCode),
		userCode:       userCode,
	}

	s.mu.Lock()
	s.pruneLocked()
	s.requests[id] = req
	s.byCode[normalizeUserCode(userCode)] = id
	s.byDevice[req.deviceCodeHash] = id
	s.mu.Unlock()

	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"device_code":               deviceCode,
		"user_code":                 userCode,
		"verification_uri":          origin + "/app/?connect=",
		"verification_uri_complete": origin + "/app/?connect=" + url.QueryEscape(userCode),
		"expires_in":                int64(requestTTL.Seconds()),
		"interval":                  deviceIntervalSeconds,
	})
}

func (s *Service) handleToken(w http.ResponseWriter, r *http.Request) {
	if openCORS(w, r) {
		return
	}
	params, err := readOAuthParams(r)
	if err != nil {
		writeOAuthErr(w, http.StatusBadRequest, "invalid_request", "Malformed request body.")
		return
	}
	origin := s.publicOrigin(r)

	switch params["grant_type"] {
	case "authorization_code":
		code := strings.TrimSpace(params["code"])
		verifier := strings.TrimSpace(params["code_verifier"])
		clientID := strings.TrimSpace(params["client_id"])
		redirURI := strings.TrimSpace(params["redirect_uri"])

		s.mu.Lock()
		s.pruneLocked()
		ic := s.codes[code]
		if ic != nil {
			delete(s.codes, code)
		}
		s.mu.Unlock()

		if ic == nil || ic.req.clientID != clientID || ic.req.redirectURI != redirURI {
			writeOAuthErr(w, http.StatusBadRequest, "invalid_grant", "Authorization code is invalid or expired.")
			return
		}
		sum := sha256.Sum256([]byte(verifier))
		if base64.RawURLEncoding.EncodeToString(sum[:]) != ic.req.challenge {
			writeOAuthErr(w, http.StatusBadRequest, "invalid_grant", "PKCE code_verifier mismatch.")
			return
		}
		key, plain, err := s.issueKey(r.Context(), ic.req.approvedUserID, ic.req.name, ic.req.clientID, ic.req.approvedScopes, ic.req.approvedExpiry)
		if err != nil {
			writeOAuthErr(w, http.StatusInternalServerError, "server_error", "Failed to issue access token.")
			return
		}
		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"access_token": plain,
			"token_type":   "Bearer",
			"scope":        strings.Join(key.Scopes, " "),
			"base_url":     origin + "/api/v1",
			"key_id":       key.ID,
		})
		return

	case "urn:ietf:params:oauth:grant-type:device_code":
		dc := strings.TrimSpace(params["device_code"])
		clientID := strings.TrimSpace(params["client_id"])
		dcHash := hashToken(dc)

		s.mu.Lock()
		s.pruneLocked()
		id := s.byDevice[dcHash]
		req := s.requests[id]
		if req == nil || (clientID != "" && req.clientID != clientID) {
			s.mu.Unlock()
			writeOAuthErr(w, http.StatusBadRequest, "expired_token", "Device code is invalid or expired.")
			return
		}
		switch req.status {
		case "pending":
			s.mu.Unlock()
			writeOAuthErr(w, http.StatusBadRequest, "authorization_pending", "Waiting for user approval.")
			return
		case "denied":
			delete(s.requests, id)
			delete(s.byDevice, dcHash)
			delete(s.byCode, normalizeUserCode(req.userCode))
			s.mu.Unlock()
			writeOAuthErr(w, http.StatusBadRequest, "access_denied", "The user denied the connection request.")
			return
		case "approved":
			delete(s.requests, id)
			delete(s.byDevice, dcHash)
			delete(s.byCode, normalizeUserCode(req.userCode))
			approvedUID := req.approvedUserID
			approvedScopes := req.approvedScopes
			approvedExpiry := req.approvedExpiry
			appName := req.name
			appClientID := req.clientID
			s.mu.Unlock()

			key, plain, err := s.issueKey(r.Context(), approvedUID, appName, appClientID, approvedScopes, approvedExpiry)
			if err != nil {
				writeOAuthErr(w, http.StatusInternalServerError, "server_error", "Failed to issue access token.")
				return
			}
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"access_token": plain,
				"token_type":   "Bearer",
				"scope":        strings.Join(key.Scopes, " "),
				"base_url":     origin + "/api/v1",
				"key_id":       key.ID,
			})
			return
		}
		s.mu.Unlock()
		writeOAuthErr(w, http.StatusBadRequest, "invalid_grant", "Invalid device authorization state.")
		return

	default:
		writeOAuthErr(w, http.StatusBadRequest, "unsupported_grant_type", "Use authorization_code or urn:ietf:params:oauth:grant-type:device_code.")
	}
}

func (s *Service) lookupRequestLocked(reference string) *connectRequest {
	s.pruneLocked()
	if req, ok := s.requests[reference]; ok {
		return req
	}
	if id, ok := s.byCode[normalizeUserCode(reference)]; ok {
		return s.requests[id]
	}
	return nil
}

func (s *Service) handleDescribeRequest(w http.ResponseWriter, r *http.Request) {
	ref := strings.TrimSpace(r.PathValue("reference"))
	s.mu.Lock()
	req := s.lookupRequestLocked(ref)
	if req == nil || req.status != "pending" {
		s.mu.Unlock()
		httpx.ErrorCode(w, http.StatusNotFound, "This connection request is invalid or expired.", "NOT_FOUND")
		return
	}
	view := map[string]any{
		"id":              req.id,
		"kind":            req.kind,
		"name":            req.name,
		"clientId":        req.clientID,
		"redirect":        req.redirect,
		"scopes":          req.scopes,
		"availableScopes": ValidScopes,
		"expiresAt":       req.expiresAt.UTC().Format(time.RFC3339),
	}
	s.mu.Unlock()
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"request": view})
}

func (s *Service) handleApproveRequest(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	ref := strings.TrimSpace(r.PathValue("reference"))
	var body struct {
		Scopes    []string `json:"scopes"`
		ExpiresAt string   `json:"expiresAt"`
	}
	_ = json.NewDecoder(http.MaxBytesReader(w, r.Body, 16<<10)).Decode(&body)
	expiresAt, err := normalizeExpiry(body.ExpiresAt, s.now())
	if err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, err.Error(), "INVALID_EXPIRY")
		return
	}

	s.mu.Lock()
	req := s.lookupRequestLocked(ref)
	if req == nil || req.status != "pending" {
		s.mu.Unlock()
		httpx.ErrorCode(w, http.StatusNotFound, "This connection request is invalid or expired.", "NOT_FOUND")
		return
	}
	req.status = "approved"
	req.approvedUserID = u.ID
	if len(body.Scopes) > 0 {
		req.approvedScopes = normalizeScopes(body.Scopes)
	} else {
		req.approvedScopes = req.scopes
	}
	req.approvedExpiry = expiresAt

	var redirectTarget *string
	if req.kind == "code" {
		authCode := randomHex(24)
		s.codes[authCode] = &issuedCode{
			req:       req,
			expiresAt: s.now().Add(codeTTL),
		}
		delete(s.requests, req.id)
		cb, err := url.Parse(req.redirectURI)
		if err == nil {
			q := cb.Query()
			q.Set("code", authCode)
			if req.state != "" {
				q.Set("state", req.state)
			}
			cb.RawQuery = q.Encode()
			t := cb.String()
			redirectTarget = &t
		}
	}
	s.mu.Unlock()

	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"ok":       true,
		"redirect": redirectTarget,
	})
}

func (s *Service) handleDenyRequest(w http.ResponseWriter, r *http.Request) {
	ref := strings.TrimSpace(r.PathValue("reference"))
	s.mu.Lock()
	req := s.lookupRequestLocked(ref)
	if req == nil || req.status != "pending" {
		s.mu.Unlock()
		httpx.ErrorCode(w, http.StatusNotFound, "This connection request is invalid or expired.", "NOT_FOUND")
		return
	}
	req.status = "denied"
	var redirectTarget *string
	if req.kind == "code" {
		delete(s.requests, req.id)
		cb, err := url.Parse(req.redirectURI)
		if err == nil {
			q := cb.Query()
			q.Set("error", "access_denied")
			if req.state != "" {
				q.Set("state", req.state)
			}
			cb.RawQuery = q.Encode()
			t := cb.String()
			redirectTarget = &t
		}
	}
	s.mu.Unlock()

	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"ok":       true,
		"redirect": redirectTarget,
	})
}
