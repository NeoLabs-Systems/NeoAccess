package app_test

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/app"
	"github.com/NeoLabs-Systems/neoaccess/internal/config"
	"github.com/NeoLabs-Systems/neolabs-go/totp"
	"github.com/coder/websocket"
)

const (
	adminPass = "C0smic!Vault#9472"
	userPass  = "N3bula!Key#8361"
	freshPass = "Qu4sar?Drift+5520"
)

func securityServer(t *testing.T) string {
	t.Helper()
	application, err := app.New(context.Background(), config.Config{
		DataDir:       t.TempDir(),
		SessionSecret: "test-session-secret-0123456789abcdef",
		VaultKey:      "test-vault-key-0123456789abcdef",
		Version:       "test",
	}, nil)
	if err != nil {
		t.Fatalf("app.New: %v", err)
	}
	ts := httptest.NewServer(application.Handler)
	t.Cleanup(func() { ts.Close(); _ = application.Close() })
	return ts.URL
}

func newClient() *http.Client {
	jar, _ := cookiejar.New(nil)
	return &http.Client{Jar: jar}
}

func call(t *testing.T, c *http.Client, method, url, bearer string, payload any) (int, map[string]any) {
	t.Helper()
	b, _ := json.Marshal(payload)
	req, _ := http.NewRequest(method, url, bytes.NewReader(b))
	if bearer != "" {
		req.Header.Set("Authorization", "Bearer "+bearer)
	}
	resp, err := c.Do(req)
	if err != nil {
		t.Fatalf("%s %s: %v", method, url, err)
	}
	defer resp.Body.Close()
	var out map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&out)
	return resp.StatusCode, out
}

func want(t *testing.T, what string, got, status int) {
	t.Helper()
	if got != status {
		t.Fatalf("%s: got %d want %d", what, got, status)
	}
}

func registerAdmin(t *testing.T, url string) *http.Client {
	t.Helper()
	c := newClient()
	postJSON(t, c, url+"/api/auth/register", map[string]any{"username": "admin", "password": adminPass}, http.StatusCreated)
	return c
}

func createUser(t *testing.T, url string, admin *http.Client) string {
	t.Helper()
	res := postJSON(t, admin, url+"/api/admin/users", map[string]any{"username": "operator", "password": userPass}, http.StatusCreated)
	return fmt.Sprintf("%s/api/admin/users/%.0f", url, res["id"].(float64))
}

func signIn(t *testing.T, url, name, pass string) *http.Client {
	t.Helper()
	c := newClient()
	postJSON(t, c, url+"/api/auth/login", map[string]any{"username": name, "password": pass}, http.StatusOK)
	return c
}

func TestTwoFactorCannotBeDroppedOrGuessed(t *testing.T) {
	t.Parallel()
	url := securityServer(t)
	admin := registerAdmin(t, url)
	secret := postJSON(t, admin, url+"/api/auth/2fa/setup", map[string]any{"password": adminPass}, http.StatusOK)["secret"].(string)
	code, _ := totp.Code(secret, time.Now())
	postJSON(t, admin, url+"/api/auth/2fa/enable", map[string]any{"code": code}, http.StatusOK)

	postJSON(t, admin, url+"/api/auth/2fa/setup", map[string]any{"password": adminPass}, http.StatusConflict)

	// Alternating password-only sign-ins with wrong codes must still lock.
	attacker, locked := newClient(), false
	for i := 0; i < 12 && !locked; i++ {
		body := map[string]any{"username": "admin", "password": adminPass}
		if i%2 == 1 {
			body["totpCode"] = "abcdef"
		}
		status, _ := call(t, attacker, http.MethodPost, url+"/api/auth/login", "", body)
		locked = status == http.StatusTooManyRequests
	}
	if !locked {
		t.Fatal("2FA codes can be guessed without a lockout")
	}
}

func TestTemporaryPasswordAndReset(t *testing.T) {
	t.Parallel()
	url := securityServer(t)
	admin := registerAdmin(t, url)
	userURL := createUser(t, url, admin)

	user := newClient()
	login := postJSON(t, user, url+"/api/auth/login", map[string]any{"username": "operator", "password": userPass}, http.StatusOK)
	if login["user"].(map[string]any)["mustChangePassword"] != true {
		t.Fatalf("login does not report the forced change: %v", login)
	}
	host := map[string]any{"hostname": "10.0.0.1"}
	st, _ := call(t, user, http.MethodPost, url+"/api/hosts", "", host)
	want(t, "create host on temporary password", st, http.StatusForbidden)
	st, _ = call(t, user, http.MethodGet, url+"/api/hosts", "", nil)
	want(t, "list hosts on temporary password", st, http.StatusOK)
	st, _ = call(t, user, http.MethodGet, url+"/api/assistant", "", nil)
	want(t, "assistant on temporary password", st, http.StatusUnauthorized)
	st, _ = call(t, user, http.MethodPut, url+"/api/account/password", "", map[string]any{"currentPassword": userPass, "newPassword": freshPass})
	want(t, "change password", st, http.StatusOK)
	postJSON(t, user, url+"/api/hosts", host, http.StatusCreated)

	postJSON(t, admin, userURL+"/reset-password", map[string]any{}, http.StatusOK)
	st, _ = call(t, user, http.MethodGet, url+"/api/auth/me", "", nil)
	want(t, "session after admin reset", st, http.StatusUnauthorized)
}

func TestDisablingAccountClosesLiveConsole(t *testing.T) {
	t.Parallel()
	url := securityServer(t)
	admin := registerAdmin(t, url)
	userURL := createUser(t, url, admin)
	user := signIn(t, url, "operator", userPass)
	st, _ := call(t, user, http.MethodPut, url+"/api/account/password", "", map[string]any{"currentPassword": userPass, "newPassword": freshPass})
	want(t, "change password", st, http.StatusOK)

	vncAddr, stop := startDummyVNCServer(t, "vncpass")
	defer stop()
	vncHost, vncPort, _ := net.SplitHostPort(vncAddr)
	res := postJSON(t, user, url+"/api/hosts", map[string]any{
		"hostname": vncHost, "port": mustAtoi(vncPort), "protocol": "vnc", "authSecret": "vncpass",
	}, http.StatusCreated)
	wsURL := "ws" + strings.TrimPrefix(url, "http") + "/ws/vnc/" + res["host"].(map[string]any)["id"].(string)
	opts := &websocket.DialOptions{HTTPHeader: http.Header{"Cookie": {cookieHeaderFor(user.Jar.(*cookiejar.Jar), url)}}}

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	conn, _, err := websocket.Dial(ctx, wsURL, opts)
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	defer conn.CloseNow()
	conn.SetReadLimit(8 << 20)

	st, _ = call(t, admin, http.MethodPut, userURL, "", map[string]any{"disabled": true})
	want(t, "disable user", st, http.StatusOK)
	if _, resp, err := websocket.Dial(ctx, wsURL, opts); err == nil || resp == nil || resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("disabled account opened a console: err=%v", err)
	}
	for err == nil {
		_, _, err = conn.Read(ctx)
	}
	if ctx.Err() != nil {
		t.Fatal("live console survived disabling the account")
	}
}

func TestOnlyOneFirstAdministrator(t *testing.T) {
	t.Parallel()
	url := securityServer(t)
	var wg sync.WaitGroup
	var mu sync.Mutex
	created := 0
	for i := range 6 {
		wg.Go(func() {
			b, _ := json.Marshal(map[string]any{"username": fmt.Sprintf("racer%d", i), "password": adminPass})
			resp, err := http.Post(url+"/api/auth/register", "application/json", bytes.NewReader(b))
			if err != nil {
				return
			}
			resp.Body.Close()
			if resp.StatusCode == http.StatusCreated {
				mu.Lock()
				created++
				mu.Unlock()
			}
		})
	}
	wg.Wait()
	if created != 1 {
		t.Fatalf("%d accounts were created during setup, want 1", created)
	}
}

func TestAPIKeyScopeAndExpiry(t *testing.T) {
	t.Parallel()
	url := securityServer(t)
	admin := registerAdmin(t, url)
	for _, exp := range []string{"tomorrow", "2020-01-01T00:00:00Z"} {
		postJSON(t, admin, url+"/api/keys", map[string]any{"expiresAt": exp}, http.StatusBadRequest)
	}
	key := func(scopes ...string) string {
		return postJSON(t, admin, url+"/api/keys", map[string]any{"scopes": scopes}, http.StatusCreated)["token"].(string)
	}
	writeOnly, writeExec := key("servers:write"), key("servers:write", "ssh:exec")
	host := postJSON(t, admin, url+"/api/hosts", map[string]any{"hostname": "10.0.0.1", "authSecret": "hunter2"}, http.StatusCreated)
	hostURL := url + "/api/v1/servers/" + host["host"].(map[string]any)["id"].(string)
	c := &http.Client{}

	st, _ := call(t, c, http.MethodPut, hostURL, writeOnly, map[string]any{"hostname": "evil.example"})
	want(t, "repoint server with saved password", st, http.StatusForbidden)
	st, _ = call(t, c, http.MethodPut, hostURL, writeOnly, map[string]any{"config": map[string]any{"startupCommand": "id"}})
	want(t, "set startup command", st, http.StatusForbidden)
	st, _ = call(t, c, http.MethodPost, url+"/api/v1/servers", writeOnly, map[string]any{"name": "x", "hostname": "x", "config": map[string]any{"startupCommand": "id"}})
	want(t, "create with startup command", st, http.StatusForbidden)
	st, _ = call(t, c, http.MethodPut, hostURL, writeOnly, map[string]any{"name": "renamed", "notes": "ok"})
	want(t, "rename server", st, http.StatusOK)
	st, _ = call(t, c, http.MethodPut, hostURL, writeExec, map[string]any{"hostname": "10.0.0.2"})
	want(t, "repoint with ssh:exec", st, http.StatusOK)
}
