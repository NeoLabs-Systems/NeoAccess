package snippets_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"os"
	"path/filepath"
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

	application, err := app.New(context.Background(), config.Config{
		DataDir:           dir,
		AppDir:            appDir,
		LandingDir:        landingDir,
		SessionSecret:     "test-session-secret-0123456789abcdef",
		VaultKey:          "test-vault-key-0123456789abcdef0123456789abcdef",
		AllowRegistration: true,
		Version:           "test",
	}, nil)
	if err != nil {
		t.Fatalf("app.New: %v", err)
	}
	srv := httptest.NewServer(application.Handler)
	return srv, func() {
		srv.Close()
		_ = application.Close()
	}
}

func registerClient(t *testing.T, baseURL, username, password string) *http.Client {
	t.Helper()
	jar, _ := cookiejar.New(nil)
	client := &http.Client{Jar: jar}
	body, _ := json.Marshal(map[string]string{
		"username": username,
		"password": password,
	})
	resp, err := client.Post(baseURL+"/api/auth/register", "application/json", bytes.NewReader(body))
	if err != nil || (resp.StatusCode != http.StatusCreated && resp.StatusCode != http.StatusOK) {
		t.Fatalf("register %s failed: err=%v status=%v", username, err, resp)
	}
	resp.Body.Close()
	return client
}

func TestSnippetHostBinding(t *testing.T) {
	srv, cleanup := newTestServer(t)
	defer cleanup()

	alice := registerClient(t, srv.URL, "alice", "K9#vM4!qR8zT2xW6")
	bob := registerClient(t, srv.URL, "bob", "M8#vK3!pR7zT4xW9")

	// Alice creates a host.
	resp, err := alice.Post(srv.URL+"/api/hosts", "application/json", bytes.NewBufferString(`{"name":"prod-1","hostname":"10.0.0.10","port":22,"protocol":"ssh"}`))
	if err != nil || resp.StatusCode != http.StatusCreated {
		t.Fatalf("alice create host failed: err=%v status=%v", err, resp)
	}
	var hostResp struct {
		Host struct {
			ID string `json:"id"`
		} `json:"host"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&hostResp)
	resp.Body.Close()
	aliceHostID := hostResp.Host.ID
	if aliceHostID == "" {
		t.Fatal("missing host id")
	}

	// Bob cannot bind a snippet to Alice's host.
	badBody, _ := json.Marshal(map[string]any{
		"name":    "Sneaky",
		"command": "uname -a",
		"hostId":  aliceHostID,
	})
	resp, err = bob.Post(srv.URL+"/api/snippets", "application/json", bytes.NewReader(badBody))
	if err != nil || resp.StatusCode != http.StatusBadRequest {
		t.Fatalf("expected 400 when binding another user's host, got err=%v status=%v", err, resp)
	}
	resp.Body.Close()

	// Alice creates a snippet bound to her host.
	createBody, _ := json.Marshal(map[string]any{
		"name":    "Uptime",
		"command": "uptime",
		"hostId":  aliceHostID,
	})
	resp, err = alice.Post(srv.URL+"/api/snippets", "application/json", bytes.NewReader(createBody))
	if err != nil || resp.StatusCode != http.StatusCreated {
		t.Fatalf("alice create snippet failed: err=%v status=%v", err, resp)
	}
	var snResp struct {
		Snippet struct {
			ID     string  `json:"id"`
			HostID *string `json:"hostId"`
		} `json:"snippet"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&snResp)
	resp.Body.Close()
	if snResp.Snippet.HostID == nil || *snResp.Snippet.HostID != aliceHostID {
		t.Fatalf("expected hostId %q, got %v", aliceHostID, snResp.Snippet.HostID)
	}

	// Alice clears hostId via PUT.
	updateBody, _ := json.Marshal(map[string]any{
		"name":    "Uptime",
		"command": "uptime",
		"hostId":  nil,
	})
	req, _ := http.NewRequest("PUT", srv.URL+"/api/snippets/"+snResp.Snippet.ID, bytes.NewReader(updateBody))
	req.Header.Set("Content-Type", "application/json")
	resp, err = alice.Do(req)
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("alice update snippet failed: err=%v status=%v", err, resp)
	}
	snResp.Snippet.HostID = nil
	_ = json.NewDecoder(resp.Body).Decode(&snResp)
	resp.Body.Close()
	if snResp.Snippet.HostID != nil {
		t.Fatalf("expected cleared hostId, got %v", *snResp.Snippet.HostID)
	}
}
