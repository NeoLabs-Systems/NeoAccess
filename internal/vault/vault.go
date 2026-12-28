package vault

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"database/sql"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"net/http"
	"strings"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/secretbox"
	"github.com/google/uuid"
	"golang.org/x/crypto/ssh"
)

const (
	KindPassword = "password"
	KindSSHKey   = "ssh_key"
	KindAPIToken = "api_token"
)

// Credential is the sanitized metadata returned by list/get endpoints.
// Raw secrets are never included in standard API responses.
type Credential struct {
	ID            string `json:"id"`
	Name          string `json:"name"`
	Kind          string `json:"kind"`
	Username      string `json:"username"`
	HasSecret     bool   `json:"hasSecret"`
	HasPassphrase bool   `json:"hasPassphrase"`
	PublicKey     string `json:"publicKey,omitempty"`
	Fingerprint   string `json:"fingerprint,omitempty"`
	Notes         string `json:"notes"`
	CreatedAt     string `json:"createdAt"`
	UpdatedAt     string `json:"updatedAt"`
}

// ResolvedCredential holds decrypted material for server-side protocol adapters.
type ResolvedCredential struct {
	Credential
	Secret     string
	Passphrase string
}

// Service manages AES-256-GCM encrypted credentials in SQLite via secretbox.
type Service struct {
	db  *dbx.DB
	box *secretbox.Box
}

// New creates a vault Service.
func New(db *dbx.DB, box *secretbox.Box) *Service {
	return &Service{db: db, box: box}
}

// Register mounts vault routes on mux.
func (s *Service) Register(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /api/vault/credentials", authSvc.RequireAuth(s.handleList))
	mux.HandleFunc("POST /api/vault/credentials", authSvc.RequireAuth(s.handleCreate))
	mux.HandleFunc("POST /api/vault/generate-key", authSvc.RequireAuth(s.handleGenerateKey))
	mux.HandleFunc("PUT /api/vault/credentials/{id}", authSvc.RequireAuth(s.handleUpdate))
	mux.HandleFunc("DELETE /api/vault/credentials/{id}", authSvc.RequireAuth(s.handleDelete))
}

// Resolve decrypts a credential owned by userID for internal protocol adapters.
func (s *Service) Resolve(ctx context.Context, userID int64, credID string) (ResolvedCredential, error) {
	var rc ResolvedCredential
	var secEnc, passEnc string
	err := s.db.R.QueryRowContext(ctx,
		`SELECT id, name, kind, username, secret_enc, passphrase_enc, public_key, fingerprint, notes, created_at, updated_at
		 FROM credentials WHERE id = ? AND user_id = ?`,
		credID, userID,
	).Scan(
		&rc.ID, &rc.Name, &rc.Kind, &rc.Username,
		&secEnc, &passEnc, &rc.PublicKey, &rc.Fingerprint,
		&rc.Notes, &rc.CreatedAt, &rc.UpdatedAt,
	)
	if err != nil {
		return ResolvedCredential{}, err
	}
	if secEnc != "" {
		rc.Secret, err = s.box.Open(secEnc)
		if err != nil {
			return ResolvedCredential{}, fmt.Errorf("vault: decrypt secret: %w", err)
		}
		rc.HasSecret = true
	}
	if passEnc != "" {
		rc.Passphrase, err = s.box.Open(passEnc)
		if err != nil {
			return ResolvedCredential{}, fmt.Errorf("vault: decrypt passphrase: %w", err)
		}
		rc.HasPassphrase = true
	}
	return rc, nil
}

func (s *Service) handleList(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	rows, err := s.db.R.QueryContext(r.Context(),
		`SELECT id, name, kind, username, secret_enc != '', passphrase_enc != '', public_key, fingerprint, notes, created_at, updated_at
		 FROM credentials WHERE user_id = ? ORDER BY lower(name) ASC`,
		u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load credentials")
		return
	}
	defer rows.Close()

	items := make([]Credential, 0)
	for rows.Next() {
		var c Credential
		if err := rows.Scan(
			&c.ID, &c.Name, &c.Kind, &c.Username,
			&c.HasSecret, &c.HasPassphrase, &c.PublicKey, &c.Fingerprint,
			&c.Notes, &c.CreatedAt, &c.UpdatedAt,
		); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Failed to decode credentials")
			return
		}
		items = append(items, c)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"credentials": items})
}

func (s *Service) handleCreate(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	var body struct {
		Name       string `json:"name"`
		Kind       string `json:"kind"`
		Username   string `json:"username"`
		Secret     string `json:"secret"`
		Passphrase string `json:"passphrase"`
		Notes      string `json:"notes"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	body.Kind = strings.TrimSpace(body.Kind)
	body.Username = strings.TrimSpace(body.Username)
	if body.Name == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Name is required", "INVALID_NAME")
		return
	}
	if !validKind(body.Kind) {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid credential kind", "INVALID_KIND")
		return
	}

	var pubKey, fingerprint string
	if body.Kind == KindSSHKey && strings.TrimSpace(body.Secret) != "" {
		pk, fp, err := inspectSSHPrivateKey([]byte(body.Secret), []byte(body.Passphrase))
		if err != nil {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid SSH private key: "+err.Error(), "INVALID_SSH_KEY")
			return
		}
		pubKey = pk
		fingerprint = fp
	}

	secEnc, err := s.box.Seal(body.Secret)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to encrypt secret")
		return
	}
	passEnc, err := s.box.Seal(body.Passphrase)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to encrypt passphrase")
		return
	}

	id := uuid.NewString()
	_, err = s.db.W.ExecContext(r.Context(),
		`INSERT INTO credentials (id, user_id, name, kind, username, secret_enc, passphrase_enc, public_key, fingerprint, notes)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, u.ID, body.Name, body.Kind, body.Username, secEnc, passEnc, pubKey, fingerprint, strings.TrimSpace(body.Notes),
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to save credential")
		return
	}

	c, err := s.getByID(r.Context(), u.ID, id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Saved credential could not be loaded")
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"credential": c})
}

func (s *Service) handleGenerateKey(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	var body struct {
		Name     string `json:"name"`
		Username string `json:"username"`
		Notes    string `json:"notes"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}
	body.Name = strings.TrimSpace(body.Name)
	if body.Name == "" {
		body.Name = "Ed25519 Key"
	}

	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to generate keypair")
		return
	}
	pemBlock, err := ssh.MarshalPrivateKey(priv, body.Name)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to encode private key")
		return
	}
	privPEM := string(pem.EncodeToMemory(pemBlock))
	sshPub, err := ssh.NewPublicKey(pub)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to encode public key")
		return
	}
	authorized := strings.TrimSpace(string(ssh.MarshalAuthorizedKey(sshPub))) + " neoaccess-" + strings.ReplaceAll(strings.ToLower(body.Name), " ", "-")
	fp := ssh.FingerprintSHA256(sshPub)

	secEnc, err := s.box.Seal(privPEM)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to seal private key")
		return
	}
	id := uuid.NewString()
	_, err = s.db.W.ExecContext(r.Context(),
		`INSERT INTO credentials (id, user_id, name, kind, username, secret_enc, passphrase_enc, public_key, fingerprint, notes)
		 VALUES (?, ?, ?, ?, ?, ?, '', ?, ?, ?)`,
		id, u.ID, body.Name, KindSSHKey, strings.TrimSpace(body.Username), secEnc, authorized, fp, strings.TrimSpace(body.Notes),
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to store generated key")
		return
	}
	c, err := s.getByID(r.Context(), u.ID, id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Generated key could not be loaded")
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"credential": c})
}

func (s *Service) handleUpdate(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	existing, err := s.Resolve(r.Context(), u.ID, id)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			httpx.ErrorCode(w, http.StatusNotFound, "Credential not found", "NOT_FOUND")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "Failed to load credential")
		return
	}

	var body struct {
		Name       *string `json:"name"`
		Username   *string `json:"username"`
		Secret     *string `json:"secret"`
		Passphrase *string `json:"passphrase"`
		Notes      *string `json:"notes"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return
	}

	name := existing.Name
	if body.Name != nil && strings.TrimSpace(*body.Name) != "" {
		name = strings.TrimSpace(*body.Name)
	}
	username := existing.Username
	if body.Username != nil {
		username = strings.TrimSpace(*body.Username)
	}
	notes := existing.Notes
	if body.Notes != nil {
		notes = strings.TrimSpace(*body.Notes)
	}
	secret := existing.Secret
	if body.Secret != nil && *body.Secret != "" {
		secret = *body.Secret
	}
	passphrase := existing.Passphrase
	if body.Passphrase != nil {
		passphrase = *body.Passphrase
	}

	pubKey := existing.PublicKey
	fingerprint := existing.Fingerprint
	if existing.Kind == KindSSHKey && (body.Secret != nil || body.Passphrase != nil) && strings.TrimSpace(secret) != "" {
		pk, fp, err := inspectSSHPrivateKey([]byte(secret), []byte(passphrase))
		if err != nil {
			httpx.ErrorCode(w, http.StatusBadRequest, "Invalid SSH private key: "+err.Error(), "INVALID_SSH_KEY")
			return
		}
		pubKey = pk
		fingerprint = fp
	}

	secEnc, err := s.box.Seal(secret)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to seal secret")
		return
	}
	passEnc, err := s.box.Seal(passphrase)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to seal passphrase")
		return
	}

	_, err = s.db.W.ExecContext(r.Context(),
		`UPDATE credentials
		 SET name = ?, username = ?, secret_enc = ?, passphrase_enc = ?, public_key = ?, fingerprint = ?, notes = ?,
		     updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
		 WHERE id = ? AND user_id = ?`,
		name, username, secEnc, passEnc, pubKey, fingerprint, notes, id, u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to update credential")
		return
	}
	c, err := s.getByID(r.Context(), u.ID, id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Updated credential could not be loaded")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"credential": c})
}

func (s *Service) handleDelete(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	res, err := s.db.W.ExecContext(r.Context(),
		`DELETE FROM credentials WHERE id = ? AND user_id = ?`, id, u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete credential")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "Credential not found", "NOT_FOUND")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Service) getByID(ctx context.Context, userID int64, id string) (Credential, error) {
	var c Credential
	err := s.db.R.QueryRowContext(ctx,
		`SELECT id, name, kind, username, secret_enc != '', passphrase_enc != '', public_key, fingerprint, notes, created_at, updated_at
		 FROM credentials WHERE id = ? AND user_id = ?`,
		id, userID,
	).Scan(
		&c.ID, &c.Name, &c.Kind, &c.Username,
		&c.HasSecret, &c.HasPassphrase, &c.PublicKey, &c.Fingerprint,
		&c.Notes, &c.CreatedAt, &c.UpdatedAt,
	)
	return c, err
}

func validKind(k string) bool {
	return k == KindPassword || k == KindSSHKey || k == KindAPIToken
}

func inspectSSHPrivateKey(pemBytes, passphrase []byte) (publicKey, fingerprint string, err error) {
	var signer ssh.Signer
	if len(passphrase) > 0 {
		signer, err = ssh.ParsePrivateKeyWithPassphrase(pemBytes, passphrase)
	} else {
		signer, err = ssh.ParsePrivateKey(pemBytes)
	}
	if err != nil {
		return "", "", err
	}
	pub := signer.PublicKey()
	return strings.TrimSpace(string(ssh.MarshalAuthorizedKey(pub))), ssh.FingerprintSHA256(pub), nil
}
