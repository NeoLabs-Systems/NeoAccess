package assistant

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	sshproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/ssh"
	"github.com/NeoLabs-Systems/neolabs-go/agent"
	"github.com/NeoLabs-Systems/neolabs-go/agent/host"
	"github.com/NeoLabs-Systems/neolabs-go/apperr"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/llm/openaichat"
	"github.com/NeoLabs-Systems/neolabs-go/neorouter"
	"github.com/NeoLabs-Systems/neolabs-go/secretbox"
)

// Service wires NeoRouter connections, AI settings, and the neolabs-go/agent/host
// conversation server for NeoAccess.
type Service struct {
	db       *dbx.DB
	box      *secretbox.Box
	authSvc  *auth.Service
	hostsSvc *hosts.Service
	extReg   *extensions.Registry
	sshGW    *sshproto.Gateway
	log      *slog.Logger

	nrClient *neorouter.Client
	llmCache *openaichat.Cache
	host     *host.Host

	// modelOverride lets tests inject a deterministic agent.Model.
	modelOverride func(userID int64) agent.Model
}

// New initializes the NeoAccess AI assistant service.
func New(
	db *dbx.DB,
	box *secretbox.Box,
	authSvc *auth.Service,
	hostsSvc *hosts.Service,
	extReg *extensions.Registry,
	sshGW *sshproto.Gateway,
	log *slog.Logger,
) *Service {
	if log == nil {
		log = slog.Default()
	}
	s := &Service{
		db:       db,
		box:      box,
		authSvc:  authSvc,
		hostsSvc: hostsSvc,
		extReg:   extReg,
		sshGW:    sshGW,
		log:      log,
		llmCache: openaichat.NewCache(),
	}

	s.nrClient = neorouter.New(neorouter.Options{
		ClientID:     "neoaccess",
		AppName:      "NeoAccess",
		Roles:        neoRouterRoles,
		AllowPrivate: true,
		Server: func() *neorouter.Connection {
			return s.serverConnection(context.Background())
		},
		Log: log,
	})

	s.host = host.New(host.Options{
		Tools: s.buildTools(),
		Store: &sqlStore{db: db},
		Log:   log,
		Caller: func(r *http.Request, use bool) (host.Key, error) {
			uid := authSvc.ActiveUserID(r)
			if uid <= 0 {
				return host.Key{}, apperr.New(http.StatusUnauthorized, "Authentication required.", "UNAUTHORIZED")
			}
			if use {
				sCfg, err := s.loadSettings(r.Context(), scopeServer)
				if err != nil {
					return host.Key{}, err
				}
				if !sCfg.Enabled {
					return host.Key{}, apperr.New(http.StatusForbidden, "AI assistant is disabled on this server.", "AI_DISABLED")
				}
				uCfg, err := s.loadSettings(r.Context(), userScope(uid))
				if err != nil {
					return host.Key{}, err
				}
				if !uCfg.Enabled {
					return host.Key{}, apperr.New(http.StatusForbidden, "Enable the AI assistant in Settings > AI first.", "AI_USER_DISABLED")
				}
			}
			return host.Key{User: strconv.FormatInt(uid, 10)}, nil
		},
		Model: func(r *http.Request, key host.Key) agent.Model {
			uid, _ := strconv.ParseInt(key.User, 10, 64)
			if s.modelOverride != nil {
				return s.modelOverride(uid)
			}
			conn := s.effectiveConnection(r.Context(), uid)
			modelID := s.effectiveModel(r.Context(), uid)
			trusted := conn != nil && s.nrClient.Trusts(conn)
			return newRouterModel(conn, modelID, trusted, s.llmCache)
		},
		RunContext: func(ctx context.Context, r *http.Request) context.Context {
			return withUserID(ctx, auth.CurrentUserID(r))
		},
		System: func(now time.Time) string {
			return fmt.Sprintf(
				"You are the assistant inside NeoAccess, a self-hosted remote access workspace for SSH, SFTP, VNC, Apple Remote Desktop, Proxmox VE, Docker, and JetKVM.\n\n"+
					"How you work:\n"+
					"- Facts about the user's servers, groups, snippets, and extensions come from tools, never from guesses.\n"+
					"- Always inspect existing servers with list_servers before editing or running commands if you are unsure of names or IDs.\n"+
					"- To change something or run an SSH command, call the tool directly with the exact settings. The app shows an approval card; do not ask \"shall I?\" in text first.\n"+
					"- Never ask for or print secrets, passwords, or private keys.\n"+
					"- Format commands and output cleanly with Markdown (inline code, fenced code blocks, short bullet lists, or concise tables).\n"+
					"- Never show raw internal UUIDs unless needed; name servers and snippets by their names.\n"+
					"- Answer in the user's language. Be brief, clear, and concrete.\n\n"+
					"Today is %s.",
				now.UTC().Format("2006-01-02"),
			)
		},
	})

	return s
}

// Close releases background NeoRouter polling goroutines.
func (s *Service) Close() {
	if s.nrClient != nil {
		s.nrClient.Close()
	}
}

// Register mounts all AI settings, NeoRouter, and agent/host conversation routes.
func (s *Service) Register(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/ai/status", s.authSvc.RequireAuth(s.handleAIStatus))
	mux.HandleFunc("PUT /api/ai/settings", s.authSvc.RequireAuth(s.handleUpdateUserAI))
	mux.HandleFunc("GET /api/ai/models", s.authSvc.RequireAuth(s.handleAIModels))

	mux.HandleFunc("GET /api/admin/ai", s.authSvc.RequireAdmin(s.handleAdminGetAI))
	mux.HandleFunc("PUT /api/admin/ai", s.authSvc.RequireAdmin(s.handleAdminUpdateAI))

	mux.HandleFunc("GET /api/neorouter", s.authSvc.RequireAuth(s.handleNeoRouterDescribe))
	mux.HandleFunc("POST /api/neorouter/connect", s.authSvc.RequireAuth(s.handleNeoRouterConnect))
	mux.HandleFunc("GET /api/neorouter/connect/{id}", s.authSvc.RequireAuth(s.handleNeoRouterStatus))
	mux.HandleFunc("DELETE /api/neorouter/{scope}", s.authSvc.RequireAuth(s.handleNeoRouterDisconnect))

	s.host.Routes(mux, "/api/assistant")
}

func (s *Service) isAdmin(ctx context.Context, userID int64) (bool, error) {
	var flag int
	if err := s.db.R.QueryRowContext(ctx, `SELECT is_admin FROM users WHERE id = ?`, userID).Scan(&flag); err != nil {
		return false, err
	}
	return flag != 0, nil
}

func (s *Service) handleAIStatus(w http.ResponseWriter, r *http.Request) {
	uid := auth.CurrentUserID(r)
	sCfg, err := s.loadSettings(r.Context(), scopeServer)
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	uCfg, err := s.loadSettings(r.Context(), userScope(uid))
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	conn := s.effectiveConnection(r.Context(), uid)
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"serverEnabled": sCfg.Enabled,
		"userEnabled":   uCfg.Enabled,
		"available":     conn != nil,
		"model":         s.effectiveModel(r.Context(), uid),
		"userModel":     uCfg.Model,
		"serverModel":   sCfg.Model,
	})
}

func (s *Service) handleUpdateUserAI(w http.ResponseWriter, r *http.Request) {
	uid := auth.CurrentUserID(r)
	var req struct {
		Enabled *bool   `json:"enabled"`
		Model   *string `json:"model"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32<<10)).Decode(&req); err != nil {
		httpx.WriteJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid request body"})
		return
	}
	cfg, err := s.loadSettings(r.Context(), userScope(uid))
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	if req.Enabled != nil {
		cfg.Enabled = *req.Enabled
		if !cfg.Enabled {
			_ = s.host.Forget(r.Context(), host.Key{User: strconv.FormatInt(uid, 10)})
		}
	}
	if req.Model != nil {
		cfg.Model = strings.TrimSpace(*req.Model)
	}
	if err := s.saveSettings(r.Context(), userScope(uid), cfg); err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	s.handleAIStatus(w, r)
}

func (s *Service) handleAIModels(w http.ResponseWriter, r *http.Request) {
	uid := auth.CurrentUserID(r)
	conn := s.effectiveConnection(r.Context(), uid)
	models := []map[string]any{
		{"id": defaultModel, "name": "NeoRouter Auto"},
	}
	if conn != nil {
		list, err := s.nrClient.ListModels(r.Context(), conn, neorouter.KindChat)
		if err == nil {
			seen := map[string]bool{defaultModel: true}
			for _, m := range list {
				id := strings.TrimSpace(m.ID)
				if id == "" || seen[id] {
					continue
				}
				seen[id] = true
				name := id
				if n, ok := m.Raw["name"].(string); ok && strings.TrimSpace(n) != "" {
					name = strings.TrimSpace(n)
				}
				models = append(models, map[string]any{
					"id":   id,
					"name": name,
				})
			}
		}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"models": models})
}

func (s *Service) handleAdminGetAI(w http.ResponseWriter, r *http.Request) {
	sCfg, err := s.loadSettings(r.Context(), scopeServer)
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	conn := s.serverConnection(r.Context())
	addr := ""
	if conn != nil {
		addr = conn.Origin()
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"enabled":            sCfg.Enabled,
		"model":              sCfg.Model,
		"neorouterConnected": conn != nil,
		"neorouterAddress":   addr,
	})
}

func (s *Service) handleAdminUpdateAI(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Enabled *bool   `json:"enabled"`
		Model   *string `json:"model"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32<<10)).Decode(&req); err != nil {
		httpx.WriteJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid request body"})
		return
	}
	cfg, err := s.loadSettings(r.Context(), scopeServer)
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	if req.Enabled != nil {
		cfg.Enabled = *req.Enabled
	}
	if req.Model != nil {
		cfg.Model = strings.TrimSpace(*req.Model)
	}
	if err := s.saveSettings(r.Context(), scopeServer, cfg); err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	s.handleAdminGetAI(w, r)
}

func (s *Service) handleNeoRouterDescribe(w http.ResponseWriter, r *http.Request) {
	uid := auth.CurrentUserID(r)
	admin, err := s.isAdmin(r.Context(), uid)
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	serverConn := s.serverConnection(r.Context())
	userConn := s.userConnection(r.Context(), uid)

	serverView := map[string]any{"connected": serverConn != nil}
	if serverConn != nil && admin {
		serverView["address"] = serverConn.Origin()
		serverView["roles"] = serverConn.Roles
	}
	userView := map[string]any{"connected": userConn != nil}
	if userConn != nil {
		userView["address"] = userConn.Origin()
		userView["roles"] = userConn.Roles
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"server": serverView,
		"user":   userView,
		"roles":  neoRouterRoles.Names(),
	})
}

func (s *Service) handleNeoRouterConnect(w http.ResponseWriter, r *http.Request) {
	uid := auth.CurrentUserID(r)
	admin, err := s.isAdmin(r.Context(), uid)
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	var req struct {
		Scope   string `json:"scope"`
		Address string `json:"address"`
		APIKey  string `json:"apiKey"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32<<10)).Decode(&req); err != nil {
		httpx.WriteJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid request body"})
		return
	}
	scope := strings.TrimSpace(req.Scope)
	if scope != neorouter.ScopeServer && scope != neorouter.ScopeUser {
		httpx.WriteJSON(w, http.StatusBadRequest, map[string]string{"error": "scope must be 'server' or 'user'"})
		return
	}
	if scope == neorouter.ScopeServer && !admin {
		httpx.WriteJSON(w, http.StatusForbidden, map[string]string{"error": "admin privileges required"})
		return
	}

	targetScope := userScope(uid)
	if scope == neorouter.ScopeServer {
		targetScope = scopeServer
	}

	// Direct manual API key mode (for self-hosted / offline NeoRouter setup).
	if strings.TrimSpace(req.APIKey) != "" {
		apiBase := neorouter.APIBase(req.Address)
		if apiBase == "" {
			httpx.WriteJSON(w, http.StatusBadRequest, map[string]string{"error": "Enter a valid NeoRouter address (e.g. https://router.example.com)."})
			return
		}
		cfg, err := s.loadSettings(r.Context(), targetScope)
		if err != nil {
			httpx.WriteError(w, r, s.log, err)
			return
		}
		cfg.NeoRouterURL = strings.TrimSuffix(apiBase, "/v1")
		cfg.NeoRouterKey = strings.TrimSpace(req.APIKey)
		cfg.NeoRouterRoles = neoRouterRoles.Names()
		if err := s.saveSettings(r.Context(), targetScope, cfg); err != nil {
			httpx.WriteError(w, r, s.log, err)
			return
		}
		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"status":  "completed",
			"address": cfg.NeoRouterURL,
		})
		return
	}

	// Standard NeoRouter OAuth 2.0 Device Flow (RFC 8628).
	started, err := s.nrClient.BeginSignIn(r.Context(), neorouter.SignIn{
		Owner:   strconv.FormatInt(uid, 10),
		Scope:   scope,
		Address: strings.TrimSpace(req.Address),
		Save: func(ctx context.Context, conn *neorouter.Connection) error {
			cfg, loadErr := s.loadSettings(ctx, targetScope)
			if loadErr != nil {
				return loadErr
			}
			cfg.NeoRouterURL = conn.Origin()
			cfg.NeoRouterKey = conn.APIKey
			cfg.NeoRouterRoles = conn.Roles
			return s.saveSettings(ctx, targetScope, cfg)
		},
	})
	if err != nil {
		var ae *apperr.Error
		if errors.As(err, &ae) {
			httpx.WriteJSON(w, ae.Status, map[string]string{"error": ae.Message, "code": ae.Code})
			return
		}
		httpx.WriteError(w, r, s.log, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, started)
}

func (s *Service) handleNeoRouterStatus(w http.ResponseWriter, r *http.Request) {
	uid := auth.CurrentUserID(r)
	status, ok := s.nrClient.SignInStatus(r.PathValue("id"), strconv.FormatInt(uid, 10))
	if !ok {
		httpx.WriteJSON(w, http.StatusNotFound, map[string]string{"error": "Sign-in expired. Start again."})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, status)
}

func (s *Service) handleNeoRouterDisconnect(w http.ResponseWriter, r *http.Request) {
	uid := auth.CurrentUserID(r)
	admin, err := s.isAdmin(r.Context(), uid)
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	scope := r.PathValue("scope")
	if scope != neorouter.ScopeServer && scope != neorouter.ScopeUser {
		httpx.WriteJSON(w, http.StatusBadRequest, map[string]string{"error": "scope must be 'server' or 'user'"})
		return
	}
	if scope == neorouter.ScopeServer && !admin {
		httpx.WriteJSON(w, http.StatusForbidden, map[string]string{"error": "admin privileges required"})
		return
	}
	targetScope := userScope(uid)
	if scope == neorouter.ScopeServer {
		targetScope = scopeServer
	}
	cfg, err := s.loadSettings(r.Context(), targetScope)
	if err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	cfg.NeoRouterURL = ""
	cfg.NeoRouterKey = ""
	if err := s.saveSettings(r.Context(), targetScope, cfg); err != nil {
		httpx.WriteError(w, r, s.log, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
