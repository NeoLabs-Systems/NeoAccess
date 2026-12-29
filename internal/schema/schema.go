package schema

import (
	"context"
	"database/sql"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
)

// Steps returns the ordered SQLite migrations applied via dbx.Migrate.
func Steps() []dbx.Step {
	return []dbx.Step{
		migration001Initial,
		migration002HostAuthAndConfig,
		migration003TotpAndAdmin,
		migration004QrLogin,
		migration005LoginFailures,
		migration006Extensions,
		migration007AccountProfile,
		migration008AssistantAndNeoRouter,
		migration009PasskeysAndPasswordReset,
		migration010OAuthAndAPIKeys,
		migration011SnippetHost,
	}
}

func migration001Initial(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS users (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			username TEXT NOT NULL UNIQUE COLLATE NOCASE,
			email TEXT NOT NULL DEFAULT '',
			password_hash TEXT NOT NULL,
			is_admin INTEGER NOT NULL DEFAULT 0,
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE TABLE IF NOT EXISTS host_groups (
			id TEXT PRIMARY KEY,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			name TEXT NOT NULL,
			icon TEXT NOT NULL DEFAULT 'dns',
			sort_order INTEGER NOT NULL DEFAULT 0,
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE INDEX IF NOT EXISTS idx_host_groups_user ON host_groups(user_id, sort_order)`,
		`CREATE TABLE IF NOT EXISTS credentials (
			id TEXT PRIMARY KEY,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			name TEXT NOT NULL,
			kind TEXT NOT NULL,
			username TEXT NOT NULL DEFAULT '',
			secret_enc TEXT NOT NULL DEFAULT '',
			passphrase_enc TEXT NOT NULL DEFAULT '',
			public_key TEXT NOT NULL DEFAULT '',
			fingerprint TEXT NOT NULL DEFAULT '',
			notes TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
			updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE INDEX IF NOT EXISTS idx_credentials_user ON credentials(user_id, name)`,
		`CREATE TABLE IF NOT EXISTS hosts (
			id TEXT PRIMARY KEY,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			group_id TEXT REFERENCES host_groups(id) ON DELETE SET NULL,
			name TEXT NOT NULL,
			hostname TEXT NOT NULL,
			port INTEGER NOT NULL DEFAULT 22,
			protocol TEXT NOT NULL DEFAULT 'ssh',
			username TEXT NOT NULL DEFAULT '',
			credential_id TEXT REFERENCES credentials(id) ON DELETE SET NULL,
			tags_json TEXT NOT NULL DEFAULT '[]',
			notes TEXT NOT NULL DEFAULT '',
			host_key_fingerprint TEXT NOT NULL DEFAULT '',
			last_connected_at TEXT,
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
			updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE INDEX IF NOT EXISTS idx_hosts_user ON hosts(user_id, name)`,
		`CREATE TABLE IF NOT EXISTS snippets (
			id TEXT PRIMARY KEY,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			name TEXT NOT NULL,
			description TEXT NOT NULL DEFAULT '',
			command TEXT NOT NULL,
			tags_json TEXT NOT NULL DEFAULT '[]',
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
			updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE INDEX IF NOT EXISTS idx_snippets_user ON snippets(user_id, name)`,
		`CREATE TABLE IF NOT EXISTS audit_logs (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			host_id TEXT,
			action TEXT NOT NULL,
			remote_addr TEXT NOT NULL DEFAULT '',
			details TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE INDEX IF NOT EXISTS idx_audit_logs_user ON audit_logs(user_id, created_at DESC)`,
	}

	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

// migration002HostAuthAndConfig adds extensible host categories, inline encrypted
// authentication (password / SSH key / API token), and a structured config_json
// column so protocol- and platform-specific options can grow cleanly without
// schema churn.
func migration002HostAuthAndConfig(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`ALTER TABLE hosts ADD COLUMN category TEXT NOT NULL DEFAULT 'remote'`,
		`ALTER TABLE hosts ADD COLUMN auth_type TEXT NOT NULL DEFAULT 'password'`,
		`ALTER TABLE hosts ADD COLUMN auth_secret_enc TEXT NOT NULL DEFAULT ''`,
		`ALTER TABLE hosts ADD COLUMN auth_passphrase_enc TEXT NOT NULL DEFAULT ''`,
		`ALTER TABLE hosts ADD COLUMN config_json TEXT NOT NULL DEFAULT '{}'`,
		`UPDATE hosts SET category = 'platform' WHERE protocol IN ('proxmox', 'jetkvm')`,
	}
	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

func migration003TotpAndAdmin(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`ALTER TABLE users ADD COLUMN totp_secret_enc TEXT NOT NULL DEFAULT ''`,
		`ALTER TABLE users ADD COLUMN totp_enabled INTEGER NOT NULL DEFAULT 0`,
		`ALTER TABLE users ADD COLUMN disabled INTEGER NOT NULL DEFAULT 0`,
		`CREATE TABLE IF NOT EXISTS app_settings (
			key TEXT PRIMARY KEY,
			value TEXT NOT NULL
		)`,
	}
	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

func migration004QrLogin(ctx context.Context, tx *sql.Tx) error {
	_, err := tx.ExecContext(ctx, `CREATE TABLE IF NOT EXISTS user_qr_login_challenges (
		id TEXT PRIMARY KEY,
		poll_token_hash TEXT UNIQUE NOT NULL,
		approve_secret_hash TEXT NOT NULL,
		status TEXT DEFAULT 'pending',
		request_user_agent TEXT,
		request_ip_address TEXT,
		request_location_label TEXT,
		request_location_json TEXT DEFAULT '{}',
		request_metadata_json TEXT DEFAULT '{}',
		approved_by_user_id TEXT,
		approved_session_hash TEXT,
		approved_metadata_json TEXT DEFAULT '{}',
		scanned_metadata_json TEXT DEFAULT '{}',
		expires_at TEXT NOT NULL,
		scanned_at TEXT,
		approved_at TEXT,
		claimed_at TEXT,
		created_at TEXT DEFAULT (datetime('now'))
	)`)
	return err
}

func migration005LoginFailures(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS login_failures (
			account_key TEXT NOT NULL,
			kind TEXT NOT NULL,
			failed_at_ms INTEGER NOT NULL
		)`,
		`CREATE INDEX IF NOT EXISTS idx_login_failures_key_time ON login_failures(account_key, failed_at_ms)`,
	}
	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

func migration006Extensions(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS extension_states (
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			extension_id TEXT NOT NULL,
			enabled INTEGER NOT NULL DEFAULT 0,
			config_json TEXT NOT NULL DEFAULT '{}',
			updated_at TEXT NOT NULL DEFAULT (datetime('now')),
			PRIMARY KEY (user_id, extension_id)
		)`,
		`CREATE TABLE IF NOT EXISTS session_recordings (
			id TEXT PRIMARY KEY,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			host_id TEXT NOT NULL,
			host_name TEXT NOT NULL,
			protocol TEXT NOT NULL,
			cols INTEGER NOT NULL DEFAULT 100,
			rows INTEGER NOT NULL DEFAULT 32,
			started_at TEXT NOT NULL,
			ended_at TEXT NOT NULL,
			duration_ms INTEGER NOT NULL DEFAULT 0,
			event_count INTEGER NOT NULL DEFAULT 0,
			size_bytes INTEGER NOT NULL DEFAULT 0,
			events_json TEXT NOT NULL DEFAULT '[]'
		)`,
		`CREATE INDEX IF NOT EXISTS idx_session_recordings_user_started ON session_recordings(user_id, started_at DESC)`,
	}
	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

func migration007AccountProfile(ctx context.Context, tx *sql.Tx) error {
	_, err := tx.ExecContext(ctx, `ALTER TABLE users ADD COLUMN display_name TEXT NOT NULL DEFAULT ''`)
	return err
}

func migration008AssistantAndNeoRouter(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS ai_settings (
			scope TEXT PRIMARY KEY,
			enabled INTEGER NOT NULL DEFAULT 0,
			model TEXT NOT NULL DEFAULT 'auto:default',
			neorouter_url TEXT NOT NULL DEFAULT '',
			neorouter_key_enc TEXT NOT NULL DEFAULT '',
			neorouter_roles_json TEXT NOT NULL DEFAULT '["chat"]',
			updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE TABLE IF NOT EXISTS assistant_chats (
			user_id TEXT NOT NULL,
			scope TEXT NOT NULL,
			state_json TEXT NOT NULL,
			updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
			PRIMARY KEY (user_id, scope)
		)`,
	}
	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

func migration009PasskeysAndPasswordReset(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`ALTER TABLE users ADD COLUMN must_change_password INTEGER NOT NULL DEFAULT 0`,
		`CREATE TABLE IF NOT EXISTS passkeys (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			credential_id TEXT NOT NULL UNIQUE,
			public_key TEXT NOT NULL,
			counter INTEGER NOT NULL DEFAULT 0,
			rp_id TEXT NOT NULL,
			transports_json TEXT NOT NULL DEFAULT '[]',
			device_type TEXT NOT NULL DEFAULT 'singleDevice',
			backed_up INTEGER NOT NULL DEFAULT 0,
			user_verified INTEGER NOT NULL DEFAULT 0,
			label TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
			last_used_at TEXT NOT NULL DEFAULT ''
		)`,
		`CREATE INDEX IF NOT EXISTS idx_passkeys_user ON passkeys(user_id)`,
		`CREATE INDEX IF NOT EXISTS idx_passkeys_rp ON passkeys(rp_id)`,
	}
	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

func migration010OAuthAndAPIKeys(ctx context.Context, tx *sql.Tx) error {
	stmts := []string{
		`CREATE TABLE IF NOT EXISTS api_keys (
			id TEXT PRIMARY KEY,
			user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
			name TEXT NOT NULL,
			client_id TEXT NOT NULL DEFAULT '',
			key_prefix TEXT NOT NULL,
			key_hash TEXT NOT NULL UNIQUE,
			scopes_json TEXT NOT NULL DEFAULT '[]',
			expires_at TEXT NOT NULL DEFAULT '',
			last_used_at TEXT NOT NULL DEFAULT '',
			created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		)`,
		`CREATE INDEX IF NOT EXISTS idx_api_keys_user ON api_keys(user_id, created_at DESC)`,
	}
	for _, stmt := range stmts {
		if _, err := tx.ExecContext(ctx, stmt); err != nil {
			return err
		}
	}
	return nil
}

func migration011SnippetHost(ctx context.Context, tx *sql.Tx) error {
	_, err := tx.ExecContext(ctx, `ALTER TABLE snippets ADD COLUMN host_id TEXT REFERENCES hosts(id) ON DELETE SET NULL`)
	return err
}

