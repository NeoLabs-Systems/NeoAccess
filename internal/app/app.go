package app

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"path/filepath"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/admin"
	"github.com/NeoLabs-Systems/neoaccess/internal/assistant"
	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/config"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions/broadcast"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions/dockerext"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions/recorder"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions/sftpext"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions/wol"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neoaccess/internal/integrations/proxmox"
	"github.com/NeoLabs-Systems/neoaccess/internal/oauth"
	sshproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/ssh"
	vncproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/vnc"
	"github.com/NeoLabs-Systems/neoaccess/internal/schema"
	"github.com/NeoLabs-Systems/neoaccess/internal/sessions"
	"github.com/NeoLabs-Systems/neoaccess/internal/snippets"
	"github.com/NeoLabs-Systems/neoaccess/internal/stats"
	"github.com/NeoLabs-Systems/neoaccess/internal/updates"
	"github.com/NeoLabs-Systems/neoaccess/internal/vault"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/health"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/secheaders"
	"github.com/NeoLabs-Systems/neolabs-go/secretbox"
	"github.com/NeoLabs-Systems/neolabs-go/sessionx"
	"github.com/NeoLabs-Systems/neolabs-go/webclient"
	"github.com/NeoLabs-Systems/neolabs-go/wsgate"
)

// App owns the initialized services, HTTP handler, and closable resources.
type App struct {
	Config  config.Config
	Handler http.Handler

	db        *dbx.DB
	web       *webclient.Handler
	sshGate   *wsgate.Gate
	vncGate   *wsgate.Gate
	log       *slog.Logger
	sessions  *sessions.Registry
	assistant *assistant.Service
}

// New initializes SQLite, migrations, secretbox, sessionx, and all NeoAccess modules.
func New(ctx context.Context, cfg config.Config, log *slog.Logger) (*App, error) {
	if log == nil {
		log = slog.Default()
	}

	dbPath := filepath.Join(cfg.DataDir, "neoaccess.db")
	db, err := dbx.Open(ctx, dbPath, dbx.Options{})
	if err != nil {
		return nil, fmt.Errorf("app: open database: %w", err)
	}
	if err := dbx.Migrate(ctx, db.W, schema.Steps()); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("app: migrate database: %w", err)
	}

	sessStore, err := sessionx.NewStore(ctx, db.W)
	if err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("app: session store: %w", err)
	}
	sessMgr, err := sessionx.NewManager(sessStore, sessionx.Options{
		Name:       "neoaccess.sid",
		Secrets:    []string{cfg.SessionSecret},
		MaxAge:     30 * 24 * time.Hour,
		TrustProxy: cfg.TrustProxy,
		Secure:     cfg.SecureCookies,
		SameSite:   http.SameSiteLaxMode,
		Rolling:    true,
		Path:       "/",
	})
	if err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("app: session manager: %w", err)
	}

	box, err := secretbox.New("enc:v1:", cfg.VaultKey)
	if err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("app: secretbox: %w", err)
	}

	authSvc := auth.New(db, box, cfg.AllowRegistration)
	authSvc.SetSessionStore(sessStore)
	authSvc.SetTrustProxy(cfg.TrustProxy)
	adminSvc := admin.New(db, authSvc, cfg.Version)
	vaultSvc := vault.New(db, box)
	hostsSvc := hosts.New(db, box)
	snippetsSvc := snippets.New(db)
	sessReg := sessions.NewRegistry(db)
	proxmoxSvc := proxmox.New(hostsSvc)

	extReg := extensions.NewRegistry(db)
	extReg.Register(recorder.New(db))
	extReg.Register(wol.New(hostsSvc))

	sshGate := wsgate.New(wsgate.Options{
		MaxMessage: 256 << 10,
		TrustProxy: cfg.TrustProxy,
		SessionKey: "userId",
	})
	sshGW := sshproto.NewGateway(sshGate, hostsSvc, vaultSvc, sessReg, log)
	sshGW.SetExtensions(extReg)
	extReg.Register(sftpext.New(hostsSvc, sshGW))
	extReg.Register(dockerext.New(hostsSvc, sshGW))
	extReg.Register(broadcast.New(hostsSvc, sshGW))
	statsSvc := stats.New(hostsSvc, sshGW)

	vncGate := wsgate.New(wsgate.Options{
		MaxMessage: 8 << 20,
		TrustProxy: cfg.TrustProxy,
		SessionKey: "userId",
	})
	vncGW := vncproto.NewGateway(vncGate, hostsSvc, sessReg, log)
	vncGW.SetExtensions(extReg)

	webHandler, err := webclient.New(webclient.Options{
		AppDir:     cfg.AppDir,
		LandingDir: cfg.LandingDir,
		SignedIn: func(r *http.Request) bool {
			return auth.CurrentUserID(r) > 0
		},
		// The landing pages load the storage notice themselves, because GitHub
		// Pages serves them without this server. The app gets the same file here.
		InjectAppHead: func(*http.Request) string {
			return `<script src="/js/cookie-notice.js" defer></script>`
		},
	})
	if err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("app: webclient: %w", err)
	}

	mux := http.NewServeMux()
	health.Register(mux, health.Options{
		Version: cfg.Version,
		Process: "neoaccess",
		Checks: map[string]health.Check{
			"database": func(ctx context.Context) error {
				return db.R.PingContext(ctx)
			},
		},
	})

	updatesSvc := &updates.Service{
		DataDir: cfg.DataDir,
		EnvFile: cfg.EnvFile,
		Version: cfg.Version,
		Log:     log,
	}

	assistantSvc := assistant.New(db, box, authSvc, hostsSvc, extReg, sshGW, log)
	oauthSvc := oauth.New(db, authSvc, hostsSvc, extReg, sshGW, cfg.TrustProxy, log)

	authSvc.Register(mux)
	adminSvc.Register(mux)
	updatesSvc.Routes(mux, authSvc.RequireAdmin)
	updatesSvc.PublicRoutes(mux)
	vaultSvc.Register(mux, authSvc)
	hostsSvc.Register(mux, authSvc)
	snippetsSvc.Register(mux, authSvc)
	sessReg.Register(mux, authSvc)
	extReg.RegisterRoutes(mux, authSvc)
	proxmoxSvc.Register(mux, authSvc)
	sshGW.Register(mux, authSvc)
	statsSvc.Register(mux, authSvc)
	vncGW.Register(mux, authSvc)
	assistantSvc.Register(mux)
	oauthSvc.Register(mux)

	mux.HandleFunc("GET /api/public/status", func(w http.ResponseWriter, r *http.Request) {
		now := time.Now().UTC()
		dbStatus := "operational"
		overall := "operational"
		note := "All NeoAccess services are running normally."
		if err := db.R.PingContext(r.Context()); err != nil {
			dbStatus = "unavailable"
			overall = "unavailable"
			note = "The database check failed."
		}
		history := make([]map[string]any, 48)
		baseHour := now.Truncate(time.Hour)
		for i := 0; i < 48; i++ {
			t := baseHour.Add(-time.Duration(47-i) * time.Hour)
			st := "unknown"
			if i == 47 {
				st = overall
			}
			history[i] = map[string]any{
				"time":   t.Format(time.RFC3339),
				"status": st,
			}
		}
		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"status":    overall,
			"note":      note,
			"updatedAt": now.Format(time.RFC3339),
			"version":   cfg.Version,
			"components": []map[string]any{
				{
					"name":        "Web Workspace & API",
					"description": "Authentication, server inventory, snippets, and web client at /app.",
					"status":      "operational",
				},
				{
					"name":        "SQLite Database",
					"description": "Encrypted vault, accounts, audit logs, and extension state.",
					"status":      dbStatus,
				},
				{
					"name":        "SSH & VNC/ARD Gateways",
					"description": "WebSocket terminal proxy and adaptive remote desktop compositor.",
					"status":      "operational",
				},
				{
					"name":        "Extensions Engine",
					"description": "Modular Session Recorder and Wake-on-LAN runtime.",
					"status":      "operational",
				},
			},
			"history": history,
		})
	})

	mux.HandleFunc("/status", func(w http.ResponseWriter, r *http.Request) {
		http.ServeFile(w, r, filepath.Join(cfg.LandingDir, "status.html"))
	})
	mux.HandleFunc("/app", webHandler.ServeApp)
	mux.HandleFunc("/app/", webHandler.ServeApp)
	mux.HandleFunc("/favicon.ico", func(w http.ResponseWriter, r *http.Request) {
		http.ServeFile(w, r, filepath.Join(cfg.AppDir, "favicon.png"))
	})
	mux.HandleFunc("/", webHandler.ServeLanding)

	secCfg := secheaders.Config{
		ReferrerPolicy: "strict-origin-when-cross-origin",
		CORP:           "same-site",
	}
	if cfg.SecureCookies {
		secCfg.HSTSMaxAgeSeconds = 31536000
	}

	handler := httpx.Chain(
		mux,
		httpx.Recover(log),
		secheaders.Middleware(secCfg),
		httpx.APICaseGuard(),
		httpx.MaxBody(4<<20),
		sessMgr.Middleware,
	)

	return &App{
		Config:    cfg,
		Handler:   handler,
		db:        db,
		web:       webHandler,
		sshGate:   sshGate,
		vncGate:   vncGate,
		log:       log,
		sessions:  sessReg,
		assistant: assistantSvc,
	}, nil
}

// Close shuts down active WebSockets, static file roots, and SQLite pools.
func (a *App) Close() error {
	if a.assistant != nil {
		a.assistant.Close()
	}
	if a.sshGate != nil {
		a.sshGate.Close()
	}
	if a.vncGate != nil {
		a.vncGate.Close()
	}
	if a.web != nil {
		_ = a.web.Close()
	}
	if a.db != nil {
		return a.db.Close()
	}
	return nil
}
