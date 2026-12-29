package oauth_test

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/NeoLabs-Systems/neoaccess/internal/app"
	"github.com/NeoLabs-Systems/neoaccess/internal/config"
)

func newTestServer(t *testing.T) (*httptest.Server, func()) {
	t.Helper()
	dir := t.TempDir()
	appDir := filepath.Join(dir, "web")
	landingDir := filepath.Join(dir, "landing")
	_ = os.MkdirAll(appDir, 0o755)
	_ = os.MkdirAll(landingDir, 0o755)
	_ = os.WriteFile(filepath.Join(appDir, "index.html"), []byte("<html>app</html>"), 0o644)
	_ = os.WriteFile(filepath.Join(landingDir, "index.html"), []byte("<html>landing</html>"), 0o644)

	cfg := config.Config{
		DataDir:           dir,
		AppDir:            appDir,
		LandingDir:        landingDir,
		SessionSecret:     "test-session-secret-0123456789abcdef",
		VaultKey:          "test-vault-key-0123456789abcdef0123456789abcdef",
		AllowRegistration: true,
		Version:           "test",
	}
	application, err := app.New(context.Background(), cfg, nil)
	if err != nil {
		t.Fatalf("app.New: %v", err)
	}
	srv := httptest.NewServer(application.Handler)
	return srv, func() {
		srv.Close()
		_ = application.Close()
	}
}

func registerUser(t *testing.T, baseURL, username, email, password string) *http.Client {
	t.Helper()
	jar, _ := cookiejar.New(nil)
	client := &http.Client{Jar: jar}
	body, _ := json.Marshal(map[string]string{
		"username": username,
		"email":    email,
		"password": password,
	})
	resp, err := client.Post(baseURL+"/api/auth/register", "application/json", bytes.NewReader(body))
	if err != nil {
		t.Fatalf("register %s: %v", username, err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusCreated && resp.StatusCode != http.StatusOK {
		t.Fatalf("register %s status %d", username, resp.StatusCode)
	}
	return client
}

func TestOAuthDiscoveryAndDocs(t *testing.T) {
	srv, cleanup := newTestServer(t)
	defer cleanup()

	// Discovery metadata
	resp, err := http.Get(srv.URL + "/.well-known/oauth-authorization-server")
	if err != nil {
		t.Fatalf("GET metadata: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("metadata status %d", resp.StatusCode)
	}
	var meta map[string]any
	if err := json.NewDecoder(resp.Body).Decode(&meta); err != nil {
		t.Fatalf("decode metadata: %v", err)
	}
	if meta["api_base_url"] != srv.URL+"/api/v1" {
		t.Fatalf("unexpected api_base_url: %v", meta["api_base_url"])
	}
	if meta["docs_url"] != srv.URL+"/api/docs" {
		t.Fatalf("unexpected docs_url: %v", meta["docs_url"])
	}

	// /api/docs (default/agent), /api/docs.md, /api/docs?format=md, and /llms.txt return Markdown
	for _, path := range []string{"/api/docs", "/api/docs.md", "/api/docs?format=md", "/llms.txt"} {
		r, err := http.Get(srv.URL + path)
		if err != nil {
			t.Fatalf("GET %s: %v", path, err)
		}
		buf := new(bytes.Buffer)
		_, _ = buf.ReadFrom(r.Body)
		r.Body.Close()
		if r.StatusCode != http.StatusOK {
			t.Fatalf("%s status %d", path, r.StatusCode)
		}
		if ct := r.Header.Get("Content-Type"); !strings.Contains(ct, "text/markdown") {
			t.Fatalf("%s unexpected content-type %q", path, ct)
		}
		if !strings.Contains(buf.String(), srv.URL+"/api/v1") {
			t.Fatalf("%s missing origin base URL", path)
		}
	}

	// Browser Accept: text/html on /api/docs returns styled HTML docs page
	htmlReq, _ := http.NewRequest("GET", srv.URL+"/api/docs", nil)
	htmlReq.Header.Set("Accept", "text/html,application/xhtml+xml,*/*;q=0.8")
	htmlResp, err := http.DefaultClient.Do(htmlReq)
	if err != nil {
		t.Fatalf("GET /api/docs HTML: %v", err)
	}
	htmlBuf := new(bytes.Buffer)
	_, _ = htmlBuf.ReadFrom(htmlResp.Body)
	htmlResp.Body.Close()
	if htmlResp.StatusCode != http.StatusOK {
		t.Fatalf("/api/docs HTML status %d", htmlResp.StatusCode)
	}
	if ct := htmlResp.Header.Get("Content-Type"); !strings.Contains(ct, "text/html") {
		t.Fatalf("/api/docs HTML unexpected content-type %q", ct)
	}
	htmlStr := htmlBuf.String()
	for _, want := range []string{"<h1>NeoAccess API</h1>", `<div class="table"><table>`, srv.URL + "/api/v1", `/api/docs.md`} {
		if !strings.Contains(htmlStr, want) {
			t.Fatalf("/api/docs HTML missing %q", want)
		}
	}

	// GET /api redirects permanently to /api/docs (like NeoRouter)
	noRedirect := &http.Client{
		CheckRedirect: func(_ *http.Request, _ []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}
	redirResp, err := noRedirect.Get(srv.URL + "/api")
	if err != nil {
		t.Fatalf("GET /api: %v", err)
	}
	redirResp.Body.Close()
	if redirResp.StatusCode != http.StatusMovedPermanently || redirResp.Header.Get("Location") != "/api/docs" {
		t.Fatalf("expected 301 -> /api/docs, got %d -> %q", redirResp.StatusCode, redirResp.Header.Get("Location"))
	}
}

func TestOAuthDeviceFlowAndAgentAPI(t *testing.T) {
	srv, cleanup := newTestServer(t)
	defer cleanup()

	alice := registerUser(t, srv.URL, "alice", "alice@example.com", "StrongPass2026!#1")
	bob := registerUser(t, srv.URL, "bob", "bob@example.com", "StrongPass2026!#2")

	// Bob creates a server that Alice's API key must NOT see.
	bobHostBody := bytes.NewBufferString(`{"name":"Bob Secret Box","hostname":"10.0.0.99","port":22,"protocol":"ssh"}`)
	resp, err := bob.Post(srv.URL+"/api/hosts", "application/json", bobHostBody)
	if err != nil || resp.StatusCode != http.StatusCreated {
		t.Fatalf("bob create host failed: err=%v status=%v", err, resp)
	}
	resp.Body.Close()

	// 1. Agent initiates Device Flow
	devReqBody := bytes.NewBufferString(`{"client_id":"neoagent","client_name":"NeoAgent","scope":"servers:read servers:write snippets:read"}`)
	resp, err = http.Post(srv.URL+"/oauth/device/code", "application/json", devReqBody)
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("device/code failed: err=%v status=%v", err, resp)
	}
	var devResp struct {
		DeviceCode string `json:"device_code"`
		UserCode   string `json:"user_code"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&devResp)
	resp.Body.Close()
	if devResp.DeviceCode == "" || devResp.UserCode == "" {
		t.Fatalf("empty device/user code: %+v", devResp)
	}

	// 2. Polling before approval returns authorization_pending
	pollBody, _ := json.Marshal(map[string]string{
		"grant_type":  "urn:ietf:params:oauth:grant-type:device_code",
		"device_code": devResp.DeviceCode,
		"client_id":   "neoagent",
	})
	resp, err = http.Post(srv.URL+"/oauth/token", "application/json", bytes.NewReader(pollBody))
	if err != nil || resp.StatusCode != http.StatusBadRequest {
		t.Fatalf("expected 400 pending, got err=%v status=%v", err, resp)
	}
	var errResp map[string]string
	_ = json.NewDecoder(resp.Body).Decode(&errResp)
	resp.Body.Close()
	if errResp["error"] != "authorization_pending" {
		t.Fatalf("expected authorization_pending, got %v", errResp)
	}

	// 3. Alice inspects and approves with narrowed scopes (only servers:read + servers:write, NOT ssh:exec)
	resp, err = alice.Get(srv.URL + "/api/oauth/requests/" + devResp.UserCode)
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("describe request failed: err=%v status=%v", err, resp)
	}
	resp.Body.Close()

	approveBody := bytes.NewBufferString(`{"scopes":["servers:read","servers:write"]}`)
	resp, err = alice.Post(srv.URL+"/api/oauth/requests/"+devResp.UserCode+"/approve", "application/json", approveBody)
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("approve failed: err=%v status=%v", err, resp)
	}
	resp.Body.Close()

	// 4. Agent polls /oauth/token and receives nac_... key
	resp, err = http.Post(srv.URL+"/oauth/token", "application/json", bytes.NewReader(pollBody))
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("token exchange failed: err=%v status=%v", err, resp)
	}
	var tokResp struct {
		AccessToken string `json:"access_token"`
		TokenType   string `json:"token_type"`
		Scope       string `json:"scope"`
		BaseURL     string `json:"base_url"`
		KeyID       string `json:"key_id"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&tokResp)
	resp.Body.Close()
	if !strings.HasPrefix(tokResp.AccessToken, "nac_") || tokResp.TokenType != "Bearer" {
		t.Fatalf("unexpected token response: %+v", tokResp)
	}

	// 5. Agent creates a server for Alice via /api/v1/servers
	req, _ := http.NewRequest("POST", tokResp.BaseURL+"/servers", bytes.NewBufferString(`{"name":"Agent Node","hostname":"192.168.1.50","port":22,"protocol":"ssh"}`))
	req.Header.Set("Authorization", "Bearer "+tokResp.AccessToken)
	req.Header.Set("Content-Type", "application/json")
	resp, err = http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != http.StatusCreated {
		t.Fatalf("POST /api/v1/servers failed: err=%v status=%v", err, resp)
	}
	var created struct {
		Server struct {
			ID string `json:"id"`
		} `json:"server"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&created)
	resp.Body.Close()

	// 6. Agent lists servers: sees ONLY Alice's server, NOT Bob's
	req, _ = http.NewRequest("GET", tokResp.BaseURL+"/servers", nil)
	req.Header.Set("Authorization", "Bearer "+tokResp.AccessToken)
	resp, err = http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/servers failed: err=%v status=%v", err, resp)
	}
	var listResp struct {
		Count   int `json:"count"`
		Servers []struct {
			Name string `json:"name"`
		} `json:"servers"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&listResp)
	resp.Body.Close()
	if listResp.Count != 1 || listResp.Servers[0].Name != "Agent Node" {
		t.Fatalf("user isolation violation or unexpected servers: %+v", listResp)
	}

	// 7. Scope enforcement: calling /exec without ssh:exec scope returns 403 INSUFFICIENT_SCOPE
	req, _ = http.NewRequest("POST", tokResp.BaseURL+"/servers/"+created.Server.ID+"/exec", bytes.NewBufferString(`{"command":"whoami"}`))
	req.Header.Set("Authorization", "Bearer "+tokResp.AccessToken)
	req.Header.Set("Content-Type", "application/json")
	resp, err = http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != http.StatusForbidden {
		t.Fatalf("expected 403 for missing ssh:exec scope, got err=%v status=%v", err, resp)
	}
	resp.Body.Close()

	// 8. Revoking the key immediately invalidates it (401)
	delReq, _ := http.NewRequest("DELETE", srv.URL+"/api/keys/"+tokResp.KeyID, nil)
	resp, err = alice.Do(delReq)
	if err != nil || (resp.StatusCode != http.StatusNoContent && resp.StatusCode != http.StatusOK) {
		t.Fatalf("revoke key failed: err=%v status=%v", err, resp)
	}
	resp.Body.Close()

	req, _ = http.NewRequest("GET", tokResp.BaseURL+"/me", nil)
	req.Header.Set("Authorization", "Bearer "+tokResp.AccessToken)
	resp, err = http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401 after revoke, got err=%v status=%v", err, resp)
	}
	resp.Body.Close()
}

func TestOAuthPKCEFlow(t *testing.T) {
	srv, cleanup := newTestServer(t)
	defer cleanup()

	alice := registerUser(t, srv.URL, "alicepkce", "alicepkce@example.com", "AliceStrongPass2026!")

	verifier := "abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	sum := sha256.Sum256([]byte(verifier))
	challenge := base64.RawURLEncoding.EncodeToString(sum[:])

	noRedirect := &http.Client{
		CheckRedirect: func(_ *http.Request, _ []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}

	authURL := srv.URL + "/oauth/authorize?response_type=code&client_id=neoagent-web&client_name=NeoAgent+Web" +
		"&redirect_uri=" + url.QueryEscape("http://127.0.0.1:9999/cb") +
		"&code_challenge=" + challenge +
		"&code_challenge_method=S256&scope=servers:read&state=xyz123"
	resp, err := noRedirect.Get(authURL)
	if err != nil || resp.StatusCode != http.StatusFound {
		t.Fatalf("authorize status: err=%v status=%v", err, resp)
	}
	loc := resp.Header.Get("Location")
	resp.Body.Close()
	parsed, _ := url.Parse(loc)
	ref := parsed.Query().Get("connect")
	if ref == "" {
		t.Fatalf("missing connect ref in redirect %q", loc)
	}

	// Approve in browser session
	resp, err = alice.Post(srv.URL+"/api/oauth/requests/"+ref+"/approve", "application/json", bytes.NewBufferString(`{"scopes":["servers:read"]}`))
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("approve PKCE failed: err=%v status=%v", err, resp)
	}
	var approveResp struct {
		Redirect string `json:"redirect"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&approveResp)
	resp.Body.Close()
	cbURL, _ := url.Parse(approveResp.Redirect)
	code := cbURL.Query().Get("code")
	if code == "" || cbURL.Query().Get("state") != "xyz123" {
		t.Fatalf("unexpected callback URL: %q", approveResp.Redirect)
	}

	// Exchange code + verifier at /oauth/token
	tokBody, _ := json.Marshal(map[string]string{
		"grant_type":    "authorization_code",
		"code":          code,
		"client_id":     "neoagent-web",
		"redirect_uri":  "http://127.0.0.1:9999/cb",
		"code_verifier": verifier,
	})
	resp, err = http.Post(srv.URL+"/oauth/token", "application/json", bytes.NewReader(tokBody))
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("PKCE token exchange failed: err=%v status=%v", err, resp)
	}
	var tokResp struct {
		AccessToken string `json:"access_token"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&tokResp)
	resp.Body.Close()
	if !strings.HasPrefix(tokResp.AccessToken, "nac_") {
		t.Fatalf("expected nac_ token, got %+v", tokResp)
	}

	// Verify /api/v1/me works for the issued key (including role/isAdmin).
	meReq, _ := http.NewRequest("GET", srv.URL+"/api/v1/me", nil)
	meReq.Header.Set("Authorization", "Bearer "+tokResp.AccessToken)
	meResp, err := http.DefaultClient.Do(meReq)
	if err != nil || meResp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/me failed: err=%v status=%v", err, meResp)
	}
	var meBody struct {
		User struct {
			Username string `json:"username"`
			Role     string `json:"role"`
			IsAdmin  bool   `json:"isAdmin"`
		} `json:"user"`
	}
	if err := json.NewDecoder(meResp.Body).Decode(&meBody); err != nil {
		meResp.Body.Close()
		t.Fatalf("decode /api/v1/me: %v", err)
	}
	meResp.Body.Close()
	if meBody.User.Username != "alicepkce" || meBody.User.Role != "admin" || !meBody.User.IsAdmin {
		t.Fatalf("unexpected /api/v1/me user: %+v", meBody.User)
	}
}
