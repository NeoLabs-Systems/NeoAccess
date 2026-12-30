package oauth

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/google/uuid"
)

const keyTokenPrefix = "nac_"

// ValidScopes defines every permission scope an external agent or OAuth app can request.
var ValidScopes = []string{
	"servers:read",
	"servers:write",
	"ssh:exec",
	"snippets:read",
	"snippets:write",
	"extensions:read",
}

// APIKey is a sanitized API key / connected app record.
type APIKey struct {
	ID         string   `json:"id"`
	UserID     int64    `json:"userId"`
	Name       string   `json:"name"`
	ClientID   string   `json:"clientId,omitempty"`
	KeyPrefix  string   `json:"keyPrefix"`
	Scopes     []string `json:"scopes"`
	ExpiresAt  string   `json:"expiresAt,omitempty"`
	LastUsedAt string   `json:"lastUsedAt,omitempty"`
	CreatedAt  string   `json:"createdAt"`
}

func (k APIKey) HasScope(scope string) bool {
	return slices.Contains(k.Scopes, scope)
}

func normalizeScopes(requested []string) []string {
	if len(requested) == 0 {
		return []string{"servers:read", "snippets:read", "extensions:read"}
	}
	seen := map[string]bool{}
	out := make([]string, 0, len(requested))
	for _, raw := range requested {
		s := strings.TrimSpace(strings.ToLower(raw))
		if slices.Contains(ValidScopes, s) && !seen[s] {
			seen[s] = true
			out = append(out, s)
		}
	}
	if len(out) == 0 {
		return []string{"servers:read"}
	}
	return out
}

// normalizeExpiry accepts an empty value (no expiry) or a future RFC 3339 time.
func normalizeExpiry(raw string, now time.Time) (string, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return "", nil
	}
	exp, err := time.Parse(time.RFC3339, raw)
	if err != nil {
		return "", errors.New("expiresAt must be an RFC 3339 time, e.g. 2030-01-31T00:00:00Z")
	}
	if !exp.After(now) {
		return "", errors.New("expiresAt must be in the future")
	}
	return exp.UTC().Format(time.RFC3339), nil
}

func hashToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

func generateAPIKeyToken() (string, error) {
	var raw [32]byte
	if _, err := rand.Read(raw[:]); err != nil {
		return "", err
	}
	return keyTokenPrefix + base64.RawURLEncoding.EncodeToString(raw[:]), nil
}

func (s *Service) issueKey(ctx context.Context, userID int64, name, clientID string, scopes []string, expiresAt string) (APIKey, string, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		name = "Connected App"
	}
	scopes = normalizeScopes(scopes)
	plain, err := generateAPIKeyToken()
	if err != nil {
		return APIKey{}, "", err
	}
	id := uuid.NewString()
	prefix := plain
	if len(prefix) > 12 {
		prefix = prefix[:12] + "…"
	}
	scopesJSON, _ := json.Marshal(scopes)
	_, err = s.db.W.ExecContext(
		ctx,
		`INSERT INTO api_keys (id, user_id, name, client_id, key_prefix, key_hash, scopes_json, expires_at)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
		id, userID, name, strings.TrimSpace(clientID), prefix, hashToken(plain), string(scopesJSON), strings.TrimSpace(expiresAt),
	)
	if err != nil {
		return APIKey{}, "", err
	}
	return APIKey{
		ID:        id,
		UserID:    userID,
		Name:      name,
		ClientID:  strings.TrimSpace(clientID),
		KeyPrefix: prefix,
		Scopes:    scopes,
		ExpiresAt: strings.TrimSpace(expiresAt),
		CreatedAt: s.now().UTC().Format(time.RFC3339),
	}, plain, nil
}

func (s *Service) authenticateAPIKey(r *http.Request) (APIKey, error) {
	token := ""
	if hdr := strings.TrimSpace(r.Header.Get("Authorization")); strings.HasPrefix(strings.ToLower(hdr), "bearer ") {
		token = strings.TrimSpace(hdr[7:])
	}
	if token == "" {
		token = strings.TrimSpace(r.Header.Get("X-API-Key"))
	}
	if !strings.HasPrefix(token, keyTokenPrefix) {
		return APIKey{}, errors.New("missing or invalid API key")
	}

	var k APIKey
	var scopesJSON string
	err := s.db.R.QueryRowContext(
		r.Context(),
		`SELECT k.id, k.user_id, k.name, k.client_id, k.key_prefix, k.scopes_json, k.expires_at, k.last_used_at, k.created_at
		 FROM api_keys k
		 JOIN users u ON u.id = k.user_id
		 WHERE k.key_hash = ? AND u.disabled = 0`,
		hashToken(token),
	).Scan(&k.ID, &k.UserID, &k.Name, &k.ClientID, &k.KeyPrefix, &scopesJSON, &k.ExpiresAt, &k.LastUsedAt, &k.CreatedAt)
	if errors.Is(err, sql.ErrNoRows) {
		return APIKey{}, errors.New("invalid API key")
	}
	if err != nil {
		return APIKey{}, err
	}
	if k.ExpiresAt != "" {
		if exp, parseErr := time.Parse(time.RFC3339, k.ExpiresAt); parseErr != nil || !s.now().Before(exp) {
			return APIKey{}, errors.New("API key expired")
		}
	}
	_ = json.Unmarshal([]byte(scopesJSON), &k.Scopes)

	// Best-effort last_used_at update
	_, _ = s.db.W.ExecContext(context.Background(),
		`UPDATE api_keys SET last_used_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now') WHERE id = ?`, k.ID)
	return k, nil
}

// --- Session-authenticated key management routes for Settings > Connected Apps & Keys ---

func (s *Service) handleListKeys(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	rows, err := s.db.R.QueryContext(
		r.Context(),
		`SELECT id, user_id, name, client_id, key_prefix, scopes_json, expires_at, last_used_at, created_at
		 FROM api_keys WHERE user_id = ? ORDER BY created_at DESC`,
		u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load API keys")
		return
	}
	defer rows.Close()

	keys := make([]APIKey, 0)
	for rows.Next() {
		var k APIKey
		var scopesJSON string
		if err := rows.Scan(&k.ID, &k.UserID, &k.Name, &k.ClientID, &k.KeyPrefix, &scopesJSON, &k.ExpiresAt, &k.LastUsedAt, &k.CreatedAt); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode API keys")
			return
		}
		_ = json.Unmarshal([]byte(scopesJSON), &k.Scopes)
		keys = append(keys, k)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{
		"keys":   keys,
		"scopes": ValidScopes,
	})
}

func (s *Service) handleCreateKey(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	var body struct {
		Name      string   `json:"name"`
		Scopes    []string `json:"scopes"`
		ExpiresAt string   `json:"expiresAt"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 16<<10)).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	expiresAt, err := normalizeExpiry(body.ExpiresAt, s.now())
	if err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, err.Error(), "INVALID_EXPIRY")
		return
	}
	key, token, err := s.issueKey(r.Context(), u.ID, body.Name, "", body.Scopes, expiresAt)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to create API key")
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{
		"key":   key,
		"token": token,
	})
}

func (s *Service) handleDeleteKey(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := strings.TrimSpace(r.PathValue("id"))
	if id == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Missing key id", "BAD_REQUEST")
		return
	}
	_, err := s.db.W.ExecContext(r.Context(), `DELETE FROM api_keys WHERE id = ? AND user_id = ?`, id, u.ID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to revoke API key")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
