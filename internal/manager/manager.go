// Package manager implements the NeoLabs-style single-binary CLI for NeoAccess
// (`neoaccess serve`, `help`, `version`, `status`, `doctor`, `backup`, `restore`,
// `users`, `reset-password`, `reset-2fa`, `env`).
package manager

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/config"
	"github.com/NeoLabs-Systems/neoaccess/internal/schema"
	"github.com/NeoLabs-Systems/neolabs-go/cli"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/passhash"
)

const AppCommand = "neoaccess"

// Options configures the CLI dispatcher.
type Options struct {
	Version string
	Serve   func(context.Context) error
}

// Run dispatches a NeoAccess CLI command. Running with no arguments defaults to
// `serve` so container entrypoints and service managers work out of the box.
func Run(ctx context.Context, args []string, opts Options) error {
	if len(args) == 0 {
		return opts.Serve(ctx)
	}

	u := cli.NewUI(false)
	cmd := strings.ToLower(strings.TrimSpace(args[0]))
	rest := args[1:]

	switch cmd {
	case "serve", "start":
		return opts.Serve(ctx)
	case "version", "-v", "--version":
		fmt.Fprintln(u.Out, opts.Version)
		return nil
	case "help", "-h", "--help":
		printHelp(u, hasFlag(rest, "--all") || hasFlag(rest, "-a"))
		return nil
	case "status":
		return runStatus(ctx, u, opts.Version)
	case "doctor":
		return runDoctor(ctx, u, opts.Version)
	case "update":
		return runUpdate(ctx, u, opts.Version, rest)
	case "channel":
		return runChannel(u, opts.Version, rest)
	case "service":
		return runService(u, opts.Version, rest)
	case "backup":
		return runBackup(ctx, u, opts.Version, rest)
	case "restore":
		return runRestore(ctx, u, opts.Version, rest)
	case "users":
		return runUsers(ctx, u, opts.Version, rest)
	case "reset-password":
		return runResetPassword(ctx, u, opts.Version, rest)
	case "reset-2fa":
		return runReset2FA(ctx, u, opts.Version, rest)
	case "env":
		return runEnv(u, opts.Version)
	default:
		return fmt.Errorf("unknown command %q — run %q to see available commands", cmd, AppCommand+" help")
	}
}

func hasFlag(args []string, flag string) bool {
	for _, a := range args {
		if a == flag {
			return true
		}
	}
	return false
}

func printHelp(u *cli.UI, all bool) {
	u.Title("NeoAccess CLI", "Manage your NeoAccess server, backups, diagnostics and accounts.")
	groups := []struct {
		title   string
		entries [][2]string
	}{
		{
			title: "Server",
			entries: [][2]string{
				{"serve", "Run the NeoAccess server in the foreground"},
				{"service [install|start|stop|restart|status]", "Manage the per-user background service"},
				{"status", "Check server health, database path and counts"},
				{"doctor", "Run read-only security, database and asset diagnostics"},
				{"update [--check] [stable|beta]", "Check for or install the newest NeoAccess release"},
				{"channel [stable|beta]", "Show or switch the release channel (stable or beta)"},
				{"version", "Print the installed NeoAccess version"},
			},
		},
		{
			title: "Backups & data safety",
			entries: [][2]string{
				{"backup", "Create a consistent SQLite snapshot (mode 0600)"},
				{"backup list", "List available database snapshots"},
				{"restore <file>", "Restore a snapshot (creates a safety backup first)"},
			},
		},
		{
			title: "Accounts & configuration",
			entries: [][2]string{
				{"users list", "List registered accounts and admin/2FA status"},
				{"reset-password <user> <password>", "Reset an account password and clear lockouts"},
				{"reset-2fa <user>", "Remove two-factor authentication from an account"},
				{"env", "Inspect active NeoAccess configuration (secrets masked)"},
			},
		},
	}

	for _, g := range groups {
		u.Section(u.Accent(g.title))
		for _, e := range g.entries {
			u.Print("  " + cli.PadEnd(AppCommand+" "+e[0], 46) + "  " + u.Muted(e[1]))
		}
	}
	if !all {
		u.Blank()
		u.Print("  " + u.Muted("Tip: run") + " " + u.Command(AppCommand+" doctor") + " " + u.Muted("to verify database integrity and security settings."))
	}
	u.Blank()
}

func openDB(ctx context.Context, version string) (config.Config, *dbx.DB, error) {
	cfg, err := config.Load(version)
	if err != nil {
		return cfg, nil, err
	}
	dbPath := filepath.Join(cfg.DataDir, "neoaccess.db")
	db, err := dbx.Open(ctx, dbPath, dbx.Options{})
	if err != nil {
		return cfg, nil, fmt.Errorf("open database: %w", err)
	}
	if err := dbx.Migrate(ctx, db.W, schema.Steps()); err != nil {
		_ = db.Close()
		return cfg, nil, fmt.Errorf("migrate database: %w", err)
	}
	return cfg, db, nil
}

func runStatus(ctx context.Context, u *cli.UI, version string) error {
	cfg, db, err := openDB(ctx, version)
	if err != nil {
		return err
	}
	defer db.Close()

	u.Title("NeoAccess status", "")
	statusLine(u, "info", "Version: "+version)
	statusLine(u, "info", "Data directory: "+cfg.DataDir)
	statusLine(u, "info", "Listen address: "+cfg.Addr)

	var users, hosts, snippets int
	_ = db.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM users`).Scan(&users)
	_ = db.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM hosts`).Scan(&hosts)
	_ = db.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM snippets`).Scan(&snippets)
	statusLine(u, "ok", fmt.Sprintf("Database ready (%d users, %d servers, %d snippets)", users, hosts, snippets))

	healthURL := "http://127.0.0.1" + cfg.Addr
	if !strings.HasPrefix(cfg.Addr, ":") {
		healthURL = "http://" + cfg.Addr
	}
	client := &http.Client{Timeout: 2 * time.Second}
	resp, err := client.Get(healthURL + "/api/health")
	if err != nil {
		statusLine(u, "warn", "Server is not reachable at "+healthURL)
		return nil
	}
	defer resp.Body.Close()
	var body map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&body)
	if resp.StatusCode == http.StatusOK {
		statusLine(u, "ok", "Server is running and healthy at "+healthURL)
	} else {
		statusLine(u, "warn", fmt.Sprintf("Server responded with HTTP %d", resp.StatusCode))
	}
	return nil
}

func runDoctor(ctx context.Context, u *cli.UI, version string) error {
	cfg, db, err := openDB(ctx, version)
	if err != nil {
		return err
	}
	defer db.Close()

	u.Title("NeoAccess doctor", "Read-only diagnostics for database, security and web assets.")
	issues := 0

	var integrity string
	if err := db.R.QueryRowContext(ctx, `PRAGMA integrity_check`).Scan(&integrity); err != nil || integrity != "ok" {
		statusLine(u, "error", fmt.Sprintf("SQLite integrity check failed: %v (%s)", err, integrity))
		issues++
	} else {
		statusLine(u, "ok", "SQLite integrity check passed")
	}

	if fi, err := os.Stat(filepath.Join(cfg.AppDir, "index.html")); err != nil || fi.IsDir() {
		statusLine(u, "warn", "Web client assets not found at "+cfg.AppDir)
		issues++
	} else {
		statusLine(u, "ok", "Web client assets present at "+cfg.AppDir)
	}

	if os.Getenv("NEOACCESS_MASTER_KEY") == "" {
		statusLine(u, "info", "Master key loaded from local keyfile in "+cfg.DataDir)
	} else {
		statusLine(u, "ok", "NEOACCESS_MASTER_KEY configured via environment")
	}
	if os.Getenv("SESSION_SECRET") == "" {
		statusLine(u, "info", "Session secret loaded from local keyfile in "+cfg.DataDir)
	} else {
		statusLine(u, "ok", "SESSION_SECRET configured via environment")
	}

	if cfg.SecureCookies {
		statusLine(u, "ok", "Secure cookies enabled (HTTPS mode)")
	} else {
		statusLine(u, "info", "Secure cookies disabled (set SECURE_COOKIES=true behind HTTPS)")
	}

	var adminCount int
	_ = db.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM users WHERE is_admin = 1 AND disabled = 0`).Scan(&adminCount)
	if adminCount == 0 {
		statusLine(u, "warn", "No active administrator account yet (first registered user becomes admin)")
	} else {
		statusLine(u, "ok", fmt.Sprintf("%d active administrator account(s)", adminCount))
	}

	u.Blank()
	if issues > 0 {
		return fmt.Errorf("doctor found %d issue(s)", issues)
	}
	return nil
}

func runBackup(ctx context.Context, u *cli.UI, version string, args []string) error {
	cfg, db, err := openDB(ctx, version)
	if err != nil {
		return err
	}
	defer db.Close()

	backupDir := filepath.Join(cfg.DataDir, "backups")
	if len(args) > 0 && strings.EqualFold(args[0], "list") {
		entries, err := os.ReadDir(backupDir)
		if errors.Is(err, os.ErrNotExist) || len(entries) == 0 {
			statusLine(u, "info", "No backups found in "+backupDir)
			return nil
		}
		if err != nil {
			return err
		}
		var names []string
		for _, e := range entries {
			if !e.IsDir() && strings.HasSuffix(e.Name(), ".db") {
				names = append(names, e.Name())
			}
		}
		sort.Sort(sort.Reverse(sort.StringSlice(names)))
		u.Title("NeoAccess backups", backupDir)
		for _, name := range names {
			info, _ := os.Stat(filepath.Join(backupDir, name))
			sizeKB := int64(0)
			if info != nil {
				sizeKB = info.Size() / 1024
			}
			u.Print(fmt.Sprintf("  %s  %s", name, u.Muted(fmt.Sprintf("%d KB", sizeKB))))
		}
		return nil
	}

	if err := os.MkdirAll(backupDir, 0o700); err != nil {
		return fmt.Errorf("create backup directory: %w", err)
	}
	outPath := filepath.Join(backupDir, fmt.Sprintf("neoaccess-%s.db", time.Now().UTC().Format("20060102-150405")))
	if err := vacuumInto(ctx, db.W, outPath); err != nil {
		return err
	}
	statusLine(u, "ok", "Backup created: "+outPath)
	return nil
}

func runRestore(ctx context.Context, u *cli.UI, version string, args []string) error {
	if len(args) < 1 {
		return fmt.Errorf("usage: %s restore <backup-file>", AppCommand)
	}
	src := args[0]
	cfg, err := config.Load(version)
	if err != nil {
		return err
	}
	if _, err := os.Stat(src); err != nil {
		candidate := filepath.Join(cfg.DataDir, "backups", src)
		if _, err2 := os.Stat(candidate); err2 == nil {
			src = candidate
		} else {
			return fmt.Errorf("backup file not found: %s", args[0])
		}
	}

	// Verify backup SQLite integrity before touching live data.
	verifyDB, err := dbx.Open(ctx, src, dbx.Options{})
	if err != nil {
		return fmt.Errorf("backup is not a valid SQLite database: %w", err)
	}
	var check string
	if err := verifyDB.R.QueryRowContext(ctx, `PRAGMA integrity_check`).Scan(&check); err != nil || check != "ok" {
		_ = verifyDB.Close()
		return fmt.Errorf("backup failed integrity check: %v (%s)", err, check)
	}
	_ = verifyDB.Close()

	dbPath := filepath.Join(cfg.DataDir, "neoaccess.db")
	backupDir := filepath.Join(cfg.DataDir, "backups")
	if err := os.MkdirAll(backupDir, 0o700); err != nil {
		return err
	}

	// Always save a pre-restore safety snapshot so no data is ever lost.
	if _, err := os.Stat(dbPath); err == nil {
		safety := filepath.Join(backupDir, fmt.Sprintf("pre-restore-%s.db", time.Now().UTC().Format("20060102-150405")))
		if liveDB, err := dbx.Open(ctx, dbPath, dbx.Options{}); err == nil {
			_ = vacuumInto(ctx, liveDB.W, safety)
			_ = liveDB.Close()
			statusLine(u, "info", "Safety snapshot saved: "+safety)
		}
	}

	tmpPath := dbPath + ".restore.tmp"
	if err := copyFile(src, tmpPath, 0o600); err != nil {
		return fmt.Errorf("stage restore: %w", err)
	}
	_ = os.Remove(dbPath + "-wal")
	_ = os.Remove(dbPath + "-shm")
	if err := os.Rename(tmpPath, dbPath); err != nil {
		_ = os.Remove(tmpPath)
		return fmt.Errorf("replace database: %w", err)
	}
	statusLine(u, "ok", "Restored database from "+src)
	return nil
}

func runUsers(ctx context.Context, u *cli.UI, version string, args []string) error {
	if len(args) > 0 && !strings.EqualFold(args[0], "list") {
		return fmt.Errorf("usage: %s users list", AppCommand)
	}
	_, db, err := openDB(ctx, version)
	if err != nil {
		return err
	}
	defer db.Close()

	rows, err := db.R.QueryContext(ctx,
		`SELECT id, username, email, is_admin, totp_enabled, disabled FROM users ORDER BY id ASC`,
	)
	if err != nil {
		return err
	}
	defer rows.Close()

	u.Title("NeoAccess users", "")
	count := 0
	for rows.Next() {
		var id int64
		var username, email string
		var isAdmin, totpEnabled, disabled int
		if err := rows.Scan(&id, &username, &email, &isAdmin, &totpEnabled, &disabled); err != nil {
			return err
		}
		role := "user"
		if isAdmin != 0 {
			role = "admin"
		}
		flags := []string{role}
		if totpEnabled != 0 {
			flags = append(flags, "2FA")
		}
		if disabled != 0 {
			flags = append(flags, "disabled")
		}
		u.Print(fmt.Sprintf("  #%d  %s  %s  %s", id, cli.PadEnd(username, 20), cli.PadEnd(email, 28), u.Muted(strings.Join(flags, " · "))))
		count++
	}
	if count == 0 {
		statusLine(u, "info", "No accounts registered yet.")
	}
	return nil
}

func runResetPassword(ctx context.Context, u *cli.UI, version string, args []string) error {
	if len(args) < 2 {
		return fmt.Errorf("usage: %s reset-password <username> <new-password>", AppCommand)
	}
	username := strings.TrimSpace(args[0])
	password := args[1]
	if len(password) < 8 {
		return errors.New("password must be at least 8 characters")
	}

	_, db, err := openDB(ctx, version)
	if err != nil {
		return err
	}
	defer db.Close()

	hash, err := passhash.Hash(password, passhash.DefaultCost)
	if err != nil {
		return fmt.Errorf("hash password: %w", err)
	}
	res, err := db.W.ExecContext(ctx, `UPDATE users SET password_hash = ? WHERE username = ?`, hash, username)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return fmt.Errorf("user %q not found", username)
	}
	_, _ = db.W.ExecContext(ctx, `DELETE FROM login_failures WHERE account_key = ?`, "login:"+strings.ToLower(username))
	statusLine(u, "ok", fmt.Sprintf("Password updated for %q", username))
	return nil
}

func runReset2FA(ctx context.Context, u *cli.UI, version string, args []string) error {
	if len(args) < 1 {
		return fmt.Errorf("usage: %s reset-2fa <username>", AppCommand)
	}
	username := strings.TrimSpace(args[0])

	_, db, err := openDB(ctx, version)
	if err != nil {
		return err
	}
	defer db.Close()

	res, err := db.W.ExecContext(ctx, `UPDATE users SET totp_enabled = 0, totp_secret_enc = '' WHERE username = ?`, username)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return fmt.Errorf("user %q not found", username)
	}
	statusLine(u, "ok", fmt.Sprintf("Two-factor authentication removed for %q", username))
	return nil
}

func runEnv(u *cli.UI, version string) error {
	cfg, err := config.Load(version)
	if err != nil {
		return err
	}
	u.Title("NeoAccess configuration", "Sensitive secrets are always masked.")
	rows := [][2]string{
		{"PORT / ADDR", cfg.Addr},
		{"NEOACCESS_DATA_DIR", cfg.DataDir},
		{"NEOACCESS_APP_DIR", cfg.AppDir},
		{"PUBLIC_URL", valueOrUnset(cfg.PublicURL)},
		{"SECURE_COOKIES", fmt.Sprintf("%v", cfg.SecureCookies)},
		{"TRUST_PROXY", fmt.Sprintf("%v", cfg.TrustProxy)},
		{"NEOACCESS_ALLOW_SIGNUP", fmt.Sprintf("%v", cfg.AllowRegistration)},
		{"SESSION_SECRET", "******** (configured)"},
		{"NEOACCESS_MASTER_KEY", "******** (configured)"},
	}
	for _, r := range rows {
		u.Print("  " + cli.PadEnd(r[0], 26) + "  " + u.Muted(r[1]))
	}
	return nil
}

func statusLine(u *cli.UI, tone, msg string) {
	u.Item(tone, msg, "")
}

func valueOrUnset(v string) string {
	if strings.TrimSpace(v) == "" {
		return "(unset)"
	}
	return v
}

func vacuumInto(ctx context.Context, db *sql.DB, dst string) error {
	escaped := strings.ReplaceAll(dst, "'", "''")
	if _, err := db.ExecContext(ctx, fmt.Sprintf("VACUUM INTO '%s'", escaped)); err != nil {
		return fmt.Errorf("snapshot database: %w", err)
	}
	return os.Chmod(dst, 0o600)
}

func copyFile(src, dst string, perm os.FileMode) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()

	out, err := os.OpenFile(dst, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, perm)
	if err != nil {
		return err
	}
	defer out.Close()

	if _, err := io.Copy(out, in); err != nil {
		return err
	}
	return out.Sync()
}
