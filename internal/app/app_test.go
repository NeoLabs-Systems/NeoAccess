package app_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/NeoLabs-Systems/neoaccess/internal/app"
	"github.com/NeoLabs-Systems/neoaccess/internal/config"
)

func TestNeoAccessCoreWorkflow(t *testing.T) {
	cfg := config.Config{
		Addr:          "127.0.0.1:0",
		DataDir:       t.TempDir(),
		SessionSecret: "test-session-secret-0123456789abcdef",
		VaultKey:      "test-vault-key-0123456789abcdef",
		Version:       "test",
	}

	application, err := app.New(context.Background(), cfg, nil)
	if err != nil {
		t.Fatalf("app.New: %v", err)
	}
	defer application.Close()

	ts := httptest.NewServer(application.Handler)
	defer ts.Close()

	jar, _ := cookiejar.New(nil)
	client := &http.Client{Jar: jar}

	// 1. Health check
	resp, err := client.Get(ts.URL + "/health/ready")
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("health/ready failed: err=%v status=%v", err, resp)
	}
	resp.Body.Close()

	// 2. Register initial admin user
	regRes := postJSON(t, client, ts.URL+"/api/auth/register", map[string]any{
		"username": "admin",
		"email":    "admin@neolabs.local",
		"password": "C0smic!Vault#9472",
	}, http.StatusCreated)
	if regRes["user"] == nil {
		t.Fatalf("expected user in register response: %v", regRes)
	}

	// 3. Generate Ed25519 SSH key in Vault
	keyRes := postJSON(t, client, ts.URL+"/api/vault/generate-key", map[string]any{
		"name":     "Homelab Key",
		"username": "root",
	}, http.StatusCreated)
	cred := keyRes["credential"].(map[string]any)
	credID := cred["id"].(string)
	if cred["publicKey"].(string) == "" || cred["fingerprint"].(string) == "" {
		t.Fatalf("expected publicKey and fingerprint, got %v", cred)
	}

	// 4. Create Host Group & Host linked to Vault credential
	grpRes := postJSON(t, client, ts.URL+"/api/groups", map[string]any{
		"name": "Homelab",
	}, http.StatusCreated)
	groupID := grpRes["group"].(map[string]any)["id"].(string)

	hostRes := postJSON(t, client, ts.URL+"/api/hosts", map[string]any{
		"name":         "Proxmox Primary",
		"hostname":     "10.0.0.10",
		"port":         22,
		"protocol":     "ssh",
		"username":     "root",
		"groupId":      groupID,
		"credentialId": credID,
		"tags":         []string{"prod", "pve"},
	}, http.StatusCreated)
	if hostRes["host"].(map[string]any)["name"] != "Proxmox Primary" {
		t.Fatalf("unexpected host: %v", hostRes)
	}

	// 5. Create Snippet
	snipRes := postJSON(t, client, ts.URL+"/api/snippets", map[string]any{
		"name":        "Docker PS",
		"description": "List running containers",
		"command":     "docker ps --format 'table {{.Names}}\\t{{.Status}}'",
		"tags":        []string{"docker"},
	}, http.StatusCreated)
	if snipRes["snippet"].(map[string]any)["name"] != "Docker PS" {
		t.Fatalf("unexpected snippet: %v", snipRes)
	}
}

func postJSON(t *testing.T, client *http.Client, url string, payload any, wantStatus int) map[string]any {
	t.Helper()
	b, _ := json.Marshal(payload)
	resp, err := client.Post(url, "application/json", bytes.NewReader(b))
	if err != nil {
		t.Fatalf("POST %s: %v", url, err)
	}
	defer resp.Body.Close()
	var out map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&out)
	if resp.StatusCode != wantStatus {
		t.Fatalf("POST %s: got %d want %d (body=%v)", url, resp.StatusCode, wantStatus, out)
	}
	return out
}

// The Flutter app shows the same storage notice as the landing pages.
func TestAppLoadsStorageNotice(t *testing.T) {
	cfg := config.Config{
		Addr:          "127.0.0.1:0",
		DataDir:       t.TempDir(),
		AppDir:        t.TempDir(),
		LandingDir:    "../../landing",
		SessionSecret: "test-session-secret-0123456789abcdef",
		VaultKey:      "test-vault-key-0123456789abcdef",
		Version:       "test",
	}
	if err := os.WriteFile(filepath.Join(cfg.AppDir, "index.html"), []byte("<html><head></head><body></body></html>"), 0o600); err != nil {
		t.Fatal(err)
	}
	application, err := app.New(context.Background(), cfg, nil)
	if err != nil {
		t.Fatalf("app.New: %v", err)
	}
	defer application.Close()

	get := func(path string) *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		application.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("GET %s: %d", path, rec.Code)
		}
		return rec
	}
	const tag = `<script src="/js/cookie-notice.js" defer></script>`
	if n := strings.Count(get("/app/").Body.String(), tag); n != 1 {
		t.Fatalf("notice tags in the app = %d, want 1", n)
	}
	get("/js/cookie-notice.js")
}
