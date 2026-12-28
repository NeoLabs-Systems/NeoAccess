package config

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// Config holds the runtime configuration for the NeoAccess server.
type Config struct {
	Addr              string
	DataDir           string
	AppDir            string
	SessionSecret     string
	VaultKey          string
	AllowRegistration bool
	TrustProxy        bool
	Version           string
}

type persistedSecrets struct {
	SessionSecret string `json:"session_secret"`
	VaultKey      string `json:"vault_key"`
}

// Load reads environment variables, applies NeoLabs defaults, and ensures
// persistent session and vault keys exist in DataDir/.secrets (0600).
func Load(version string) (Config, error) {
	cfg := Config{
		Addr:              envOr("NEOACCESS_ADDR", "127.0.0.1:8090"),
		DataDir:           envOr("NEOACCESS_DATA_DIR", "./data"),
		AppDir:            envOr("NEOACCESS_APP_DIR", "./flutter_app/build/web"),
		SessionSecret:     strings.TrimSpace(os.Getenv("NEOACCESS_SESSION_SECRET")),
		VaultKey:          strings.TrimSpace(os.Getenv("NEOACCESS_VAULT_KEY")),
		AllowRegistration: envBool("NEOACCESS_ALLOW_REGISTRATION", false),
		TrustProxy:        envBool("NEOACCESS_TRUST_PROXY", false),
		Version:           version,
	}

	if err := os.MkdirAll(cfg.DataDir, 0o700); err != nil {
		return Config{}, fmt.Errorf("config: create data dir: %w", err)
	}

	if cfg.SessionSecret == "" || cfg.VaultKey == "" {
		sec, err := loadOrCreateSecrets(filepath.Join(cfg.DataDir, ".secrets"))
		if err != nil {
			return Config{}, err
		}
		if cfg.SessionSecret == "" {
			cfg.SessionSecret = sec.SessionSecret
		}
		if cfg.VaultKey == "" {
			cfg.VaultKey = sec.VaultKey
		}
	}

	return cfg, nil
}

func loadOrCreateSecrets(path string) (persistedSecrets, error) {
	var sec persistedSecrets
	raw, err := os.ReadFile(path)
	if err == nil {
		if json.Unmarshal(raw, &sec) == nil && sec.SessionSecret != "" && sec.VaultKey != "" {
			return sec, nil
		}
	}
	if sec.SessionSecret == "" {
		sec.SessionSecret, err = randomHex(32)
		if err != nil {
			return sec, err
		}
	}
	if sec.VaultKey == "" {
		sec.VaultKey, err = randomHex(32)
		if err != nil {
			return sec, err
		}
	}
	out, err := json.MarshalIndent(sec, "", "  ")
	if err != nil {
		return sec, fmt.Errorf("config: marshal secrets: %w", err)
	}
	if err := os.WriteFile(path, out, 0o600); err != nil {
		return sec, fmt.Errorf("config: write secrets: %w", err)
	}
	return sec, nil
}

func randomHex(n int) (string, error) {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("config: random bytes: %w", err)
	}
	return hex.EncodeToString(b), nil
}

func envOr(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func envBool(key string, fallback bool) bool {
	v := strings.TrimSpace(os.Getenv(key))
	if v == "" {
		return fallback
	}
	b, err := strconv.ParseBool(v)
	if err != nil {
		return fallback
	}
	return b
}
