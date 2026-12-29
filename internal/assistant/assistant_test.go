package assistant

import (
	"context"
	"path/filepath"
	"testing"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neoaccess/internal/schema"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/secretbox"
)

func TestAssistantToolsAndIsolation(t *testing.T) {
	ctx := context.Background()
	db, err := dbx.Open(ctx, filepath.Join(t.TempDir(), "test.db"), dbx.Options{})
	if err != nil {
		t.Fatalf("open db: %v", err)
	}
	defer db.Close()
	if err := dbx.Migrate(ctx, db.W, schema.Steps()); err != nil {
		t.Fatalf("migrate: %v", err)
	}
	box, err := secretbox.New("enc:v1:", "0123456789abcdef0123456789abcdef")
	if err != nil {
		t.Fatalf("secretbox: %v", err)
	}

	// Create two distinct users
	if _, err := db.W.ExecContext(ctx, `INSERT INTO users (id, username, email, password_hash, is_admin) VALUES (1, 'alice', 'a@test', 'h', 1), (2, 'bob', 'b@test', 'h', 0)`); err != nil {
		t.Fatalf("seed users: %v", err)
	}

	authSvc := auth.New(db, box, true)
	hostsSvc := hosts.New(db, box)
	extReg := extensions.NewRegistry(db)
	svc := New(db, box, authSvc, hostsSvc, extReg, nil, nil)
	defer svc.Close()

	// 1. Encrypted NeoRouter config roundtrip
	if err := svc.saveSettings(ctx, scopeServer, scopeSettings{
		Enabled:      true,
		Model:        "auto:default",
		NeoRouterURL: "https://router.local",
		NeoRouterKey: "nr_secret_key_123",
	}); err != nil {
		t.Fatalf("saveSettings: %v", err)
	}
	loaded, err := svc.loadSettings(ctx, scopeServer)
	if err != nil {
		t.Fatalf("loadSettings: %v", err)
	}
	if !loaded.Enabled || loaded.NeoRouterKey != "nr_secret_key_123" || loaded.NeoRouterURL != "https://router.local" {
		t.Fatalf("unexpected loaded settings: %+v", loaded)
	}

	// 2. Tools: create_server & create_snippet for Alice (user 1)
	reg := svc.buildTools()
	createServer, ok := reg.Tool("create_server")
	if !ok || !createServer.Write {
		t.Fatalf("create_server tool missing or not marked Write")
	}
	aliceCtx := withUserID(ctx, 1)
	bobCtx := withUserID(ctx, 2)

	if _, err := createServer.Run(aliceCtx, map[string]any{
		"name":     "Alice Prod",
		"hostname": "10.0.0.10",
		"port":     22,
		"protocol": "ssh",
		"username": "root",
	}); err != nil {
		t.Fatalf("create_server: %v", err)
	}

	listServers, _ := reg.Tool("list_servers")
	aliceRes, err := listServers.Run(aliceCtx, nil)
	if err != nil {
		t.Fatalf("list_servers alice: %v", err)
	}
	if len(aliceRes.Data.([]map[string]any)) != 1 {
		t.Fatalf("expected 1 server for alice, got %v", aliceRes.Data)
	}

	// Bob must NOT see Alice's servers
	bobRes, err := listServers.Run(bobCtx, nil)
	if err != nil {
		t.Fatalf("list_servers bob: %v", err)
	}
	if len(bobRes.Data.([]map[string]any)) != 0 {
		t.Fatalf("expected 0 servers for bob (strict isolation), got %v", bobRes.Data)
	}

	// Snippet creation + isolation
	createSnippet, ok := reg.Tool("create_snippet")
	if !ok || !createSnippet.Write {
		t.Fatalf("create_snippet tool missing or not marked Write")
	}
	if _, err := createSnippet.Run(aliceCtx, map[string]any{
		"name":    "Disk check",
		"command": "df -h",
	}); err != nil {
		t.Fatalf("create_snippet: %v", err)
	}
	listSnippets, _ := reg.Tool("list_snippets")
	bobSnippets, err := listSnippets.Run(bobCtx, nil)
	if err != nil {
		t.Fatalf("list_snippets bob: %v", err)
	}
	if len(bobSnippets.Data.([]map[string]any)) != 0 {
		t.Fatalf("expected 0 snippets for bob, got %v", bobSnippets.Data)
	}
}
