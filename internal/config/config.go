package config

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// Config holds the runtime configuration for the NeoAccess server, following
// the shared NeoLabs environment variable conventions (NeoCloud / NeoRouter).
type Config struct {
	Addr              string
	PublicURL         string
	AllowedOrigins    []string
	DataDir           string
	AppDir            string
	LandingDir        string
	EnvFile           string
	SessionSecret     string
	VaultKey          string
	AllowRegistration bool
	TrustProxy        bool
	SecureCookies     bool
	LogLevel          string
	AnalyticsEnabled  bool
	Version           string
}

type persistedSecrets struct {
	SessionSecret string `json:"session_secret"`
	VaultKey      string `json:"vault_key"`
}

// Load reads NeoLabs-standard environment variables (with backward-compatible
// NEOACCESS_* fallbacks), applies safe defaults, and ensures persistent
// session and master encryption keys exist in DataDir/.secrets (0600).
func Load(version string) (Config, error) {
	addr := strings.TrimSpace(os.Getenv("NEOACCESS_ADDR"))
	if addr == "" {
		host := envFirst("", "NEOACCESS_HOST", "HOST")
		port := envFirst("8090", "NEOACCESS_PORT", "PORT")
		if host == "" {
			host = "127.0.0.1"
		}
		addr = net.JoinHostPort(host, port)
	}

	publicURL := strings.TrimRight(envFirst("", "PUBLIC_URL", "NEOACCESS_PUBLIC_URL"), "/")
	isHTTPSPublic := strings.HasPrefix(strings.ToLower(publicURL), "https://")

	trustProxy := envBoolFirst(isHTTPSPublic, "TRUST_PROXY", "NEOACCESS_TRUST_PROXY")
	secureCookies := envBoolFirst(isHTTPSPublic, "SECURE_COOKIES", "NEOACCESS_SECURE_COOKIES")

	var allowedOrigins []string
	if rawOrigins := envFirst("", "ALLOWED_ORIGINS", "NEOACCESS_ALLOWED_ORIGINS"); rawOrigins != "" {
		for _, part := range strings.Split(rawOrigins, ",") {
			if trimmed := strings.TrimSpace(part); trimmed != "" {
				allowedOrigins = append(allowedOrigins, trimmed)
			}
		}
	}

	cfg := Config{
		Addr:              addr,
		PublicURL:         publicURL,
		AllowedOrigins:    allowedOrigins,
		DataDir:           envFirst("./data", "NEOACCESS_DATA_DIR", "DATA_DIR"),
		AppDir:            envFirst("./flutter_app/build/web", "NEOACCESS_APP_DIR"),
		LandingDir:        envFirst("./landing", "NEOACCESS_LANDING_DIR"),
		EnvFile:           envFirst(".env", "NEOACCESS_ENV_FILE"),
		SessionSecret:     envFirst("", "SESSION_SECRET", "NEOACCESS_SESSION_SECRET"),
		VaultKey:          envFirst("", "NEOACCESS_MASTER_KEY", "NEOACCESS_VAULT_KEY"),
		AllowRegistration: envBoolFirst(false, "NEOACCESS_ALLOW_SIGNUP", "NEOACCESS_ALLOW_REGISTRATION"),
		TrustProxy:        trustProxy,
		SecureCookies:     secureCookies,
		LogLevel:          strings.ToLower(envFirst("info", "NEOACCESS_LOG_LEVEL", "LOG_LEVEL")),
		AnalyticsEnabled:  envBoolFirst(true, "ANALYTICS_ENABLED"),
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

func envFirst(fallback string, keys ...string) string {
	for _, key := range keys {
		if v := strings.TrimSpace(os.Getenv(key)); v != "" {
			return v
		}
	}
	return fallback
}

func envBoolFirst(fallback bool, keys ...string) bool {
	for _, key := range keys {
		v := strings.TrimSpace(os.Getenv(key))
		if v == "" {
			continue
		}
		if b, err := strconv.ParseBool(v); err == nil {
			return b
		}
	}
	return fallback
}
