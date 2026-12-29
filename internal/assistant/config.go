package assistant

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/neorouter"
)

const (
	scopeServer  = "server"
	defaultModel = "auto:default"
)

var neoRouterRoles = neorouter.Roles{
	{Name: "chat", Kind: neorouter.KindChat},
}

func userScope(userID int64) string {
	return fmt.Sprintf("user:%d", userID)
}

type scopeSettings struct {
	Enabled        bool
	Model          string
	NeoRouterURL   string
	NeoRouterKey   string
	NeoRouterRoles []string
}

func (s *Service) loadSettings(ctx context.Context, scope string) (scopeSettings, error) {
	var (
		enabled   int
		model     string
		nrURL     string
		nrKeyEnc  string
		rolesJSON string
	)
	err := s.db.R.QueryRowContext(
		ctx,
		`SELECT enabled, model, neorouter_url, neorouter_key_enc, neorouter_roles_json
		 FROM ai_settings WHERE scope = ?`,
		scope,
	).Scan(&enabled, &model, &nrURL, &nrKeyEnc, &rolesJSON)
	if errors.Is(err, sql.ErrNoRows) {
		return scopeSettings{
			Model:          defaultModel,
			NeoRouterRoles: neoRouterRoles.Names(),
		}, nil
	}
	if err != nil {
		return scopeSettings{}, err
	}

	var key string
	if nrKeyEnc != "" {
		dec, decErr := s.box.Open(nrKeyEnc)
		if decErr == nil {
			key = dec
		}
	}
	var roles []string
	if rolesJSON != "" {
		_ = json.Unmarshal([]byte(rolesJSON), &roles)
	}
	if len(roles) == 0 {
		roles = neoRouterRoles.Names()
	}
	if strings.TrimSpace(model) == "" {
		model = defaultModel
	}
	return scopeSettings{
		Enabled:        enabled != 0,
		Model:          model,
		NeoRouterURL:   strings.TrimSpace(nrURL),
		NeoRouterKey:   strings.TrimSpace(key),
		NeoRouterRoles: roles,
	}, nil
}

func (s *Service) saveSettings(ctx context.Context, scope string, cfg scopeSettings) error {
	var encKey string
	if strings.TrimSpace(cfg.NeoRouterKey) != "" {
		var err error
		encKey, err = s.box.Seal(strings.TrimSpace(cfg.NeoRouterKey))
		if err != nil {
			return err
		}
	}
	roles := neoRouterRoles.Pick(cfg.NeoRouterRoles)
	if len(roles) == 0 {
		roles = neoRouterRoles.Names()
	}
	rolesBytes, _ := json.Marshal(roles)
	model := strings.TrimSpace(cfg.Model)
	if model == "" {
		model = defaultModel
	}
	en := 0
	if cfg.Enabled {
		en = 1
	}
	_, err := s.db.W.ExecContext(
		ctx,
		`INSERT INTO ai_settings (scope, enabled, model, neorouter_url, neorouter_key_enc, neorouter_roles_json, updated_at)
		 VALUES (?, ?, ?, ?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		 ON CONFLICT(scope) DO UPDATE SET
		   enabled = excluded.enabled,
		   model = excluded.model,
		   neorouter_url = excluded.neorouter_url,
		   neorouter_key_enc = excluded.neorouter_key_enc,
		   neorouter_roles_json = excluded.neorouter_roles_json,
		   updated_at = excluded.updated_at`,
		scope, en, model, strings.TrimSpace(cfg.NeoRouterURL), encKey, string(rolesBytes),
	)
	return err
}

func (s *Service) serverConnection(ctx context.Context) *neorouter.Connection {
	cfg, err := s.loadSettings(ctx, scopeServer)
	if err == nil && cfg.NeoRouterURL != "" && cfg.NeoRouterKey != "" {
		return neorouter.Connect(neorouter.ScopeServer, cfg.NeoRouterURL, cfg.NeoRouterKey, cfg.NeoRouterRoles)
	}
	return neorouter.FromEnv(os.Getenv, neoRouterRoles)
}

func (s *Service) userConnection(ctx context.Context, userID int64) *neorouter.Connection {
	cfg, err := s.loadSettings(ctx, userScope(userID))
	if err == nil && cfg.NeoRouterURL != "" && cfg.NeoRouterKey != "" {
		return neorouter.Connect(neorouter.ScopeUser, cfg.NeoRouterURL, cfg.NeoRouterKey, cfg.NeoRouterRoles)
	}
	return nil
}

// effectiveConnection prefers the user's personal NeoRouter connection if set,
// otherwise falls back to the server-wide NeoRouter connection.
func (s *Service) effectiveConnection(ctx context.Context, userID int64) *neorouter.Connection {
	if u := s.userConnection(ctx, userID); u != nil {
		return u
	}
	return s.serverConnection(ctx)
}

func (s *Service) effectiveModel(ctx context.Context, userID int64) string {
	if uCfg, err := s.loadSettings(ctx, userScope(userID)); err == nil && uCfg.Model != "" && uCfg.Model != defaultModel {
		return uCfg.Model
	}
	if sCfg, err := s.loadSettings(ctx, scopeServer); err == nil && sCfg.Model != "" {
		return sCfg.Model
	}
	return defaultModel
}
