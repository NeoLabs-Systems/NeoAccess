package auth

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"strconv"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/apperr"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/qrlogin"
	"github.com/NeoLabs-Systems/neolabs-go/sessionx"
	"github.com/NeoLabs-Systems/neolabs-go/userid"
)

// QRChallenge is what the signing-in screen shows and polls with.
type QRChallenge struct {
	ChallengeID string `json:"challengeId"`
	PollToken   string `json:"pollToken"`
	ExpiresAt   string `json:"expiresAt"`
	Status      string `json:"status"`
	QRPayload   string `json:"qrPayload"`
	BackendURL  string `json:"backendUrl"`
}

func (s *Service) qr() *qrlogin.Store {
	if s.qrStore == nil {
		s.qrStore = &qrlogin.Store{DB: s.db}
	}
	return s.qrStore
}

func requestBaseURL(r *http.Request) string {
	scheme := "http"
	if r.TLS != nil {
		scheme = "https"
	}
	if proto := strings.TrimSpace(r.Header.Get("X-Forwarded-Proto")); proto != "" {
		if idx := strings.IndexByte(proto, ','); idx > 0 {
			proto = proto[:idx]
		}
		scheme = strings.TrimSpace(proto)
	}
	host := r.Host
	if fwd := strings.TrimSpace(r.Header.Get("X-Forwarded-Host")); fwd != "" {
		if idx := strings.IndexByte(fwd, ','); idx > 0 {
			fwd = fwd[:idx]
		}
		host = strings.TrimSpace(fwd)
	}
	return scheme + "://" + host
}

func writeQRError(w http.ResponseWriter, err error) {
	var ae *apperr.Error
	if errors.As(err, &ae) {
		httpx.ErrorCode(w, ae.Status, ae.Message, ae.Code)
		return
	}
	httpx.Error(w, http.StatusInternalServerError, "QR login request failed")
}

func (s *Service) handleQRChallenge(w http.ResponseWriter, r *http.Request) {
	var body struct {
		RequestMetadata any `json:"requestMetadata"`
	}
	if r.Body != nil {
		_ = json.NewDecoder(r.Body).Decode(&body)
	}
	baseURL := requestBaseURL(r)
	created, err := s.qr().Create(r.Context(), qrlogin.Request{
		UserAgent: r.UserAgent(),
		IPAddress: s.clientIP(r),
		Metadata:  body.RequestMetadata,
	})
	if err != nil {
		writeQRError(w, err)
		return
	}
	query := url.Values{
		"qr_login":  {"1"},
		"challenge": {created.ChallengeID},
		"secret":    {created.ApproveSecret},
	}
	httpx.WriteJSON(w, http.StatusOK, QRChallenge{
		ChallengeID: created.ChallengeID,
		PollToken:   created.PollToken,
		ExpiresAt:   created.ExpiresAt,
		Status:      created.Status,
		QRPayload:   baseURL + "/app/?" + query.Encode(),
		BackendURL:  baseURL,
	})
}

func decodePollBody(w http.ResponseWriter, r *http.Request) (token, knownStatus string, ok bool) {
	var body struct {
		Token       string `json:"token"`
		KnownStatus string `json:"knownStatus"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return "", "", false
	}
	token = strings.TrimSpace(body.Token)
	if token == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "QR login poll token is required", "BAD_REQUEST")
		return "", "", false
	}
	return token, strings.TrimSpace(body.KnownStatus), true
}

func (s *Service) handleQRStatus(w http.ResponseWriter, r *http.Request) {
	token, known, ok := decodePollBody(w, r)
	if !ok {
		return
	}
	var (
		poll *qrlogin.Poll
		err  error
	)
	if known == "" {
		poll, err = s.qr().PollStatus(r.Context(), r.PathValue("id"), token)
	} else {
		poll, err = s.qr().WaitForChange(r.Context(), r.PathValue("id"), token, known, qrlogin.LongPollMax)
	}
	if r.Context().Err() != nil {
		return
	}
	if err != nil {
		writeQRError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, poll)
}

func (s *Service) handleQRCancel(w http.ResponseWriter, r *http.Request) {
	token, _, ok := decodePollBody(w, r)
	if !ok {
		return
	}
	if err := s.qr().Cancel(r.Context(), r.PathValue("id"), token); err != nil {
		writeQRError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"success": true})
}

func (s *Service) handleQRClaim(w http.ResponseWriter, r *http.Request) {
	token, _, ok := decodePollBody(w, r)
	if !ok {
		return
	}
	ctx := context.WithoutCancel(r.Context())
	claimed, err := s.qr().Claim(ctx, r.PathValue("id"), token)
	if err != nil {
		writeQRError(w, err)
		return
	}
	uid, err := strconv.ParseInt(string(claimed.UserID), 10, 64)
	if err != nil || uid <= 0 {
		httpx.ErrorCode(w, http.StatusUnauthorized, "Approved account no longer exists", "UNAUTHORIZED")
		return
	}
	u, err := s.getUserByID(ctx, uid)
	if err != nil || u.Disabled {
		httpx.ErrorCode(w, http.StatusForbidden, "Account is disabled or unavailable", "ACCOUNT_DISABLED")
		return
	}
	if sess := sessionx.FromContext(r.Context()); sess != nil {
		sess.Regenerate()
		sess.Set(sessionUserKey, u.ID)
		s.recordSessionMeta(r, sess, true)
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"user": u})
}

type qrScanBody struct {
	ChallengeID      string `json:"challengeId"`
	Secret           string `json:"secret"`
	ScannerMetadata  any    `json:"scannerMetadata"`
	ApprovalMetadata any    `json:"approvalMetadata"`
}

func decodeScanBody(w http.ResponseWriter, r *http.Request) (qrScanBody, bool) {
	var body qrScanBody
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid request body", "BAD_REQUEST")
		return body, false
	}
	body.ChallengeID = strings.TrimSpace(body.ChallengeID)
	body.Secret = strings.TrimSpace(body.Secret)
	if body.ChallengeID == "" || body.Secret == "" {
		httpx.ErrorCode(w, http.StatusBadRequest, "Challenge ID and QR secret are required", "BAD_REQUEST")
		return body, false
	}
	return body, true
}

func (s *Service) handleQRResolve(w http.ResponseWriter, r *http.Request) {
	body, ok := decodeScanBody(w, r)
	if !ok {
		return
	}
	challenge, err := s.qr().MarkScanned(r.Context(), body.ChallengeID, body.Secret, body.ScannerMetadata)
	if err != nil {
		writeQRError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, challenge)
}

func (s *Service) handleQRApprove(w http.ResponseWriter, r *http.Request) {
	body, ok := decodeScanBody(w, r)
	if !ok {
		return
	}
	u, _ := UserFromContext(r.Context())
	challenge, err := s.qr().Approve(r.Context(), body.ChallengeID, body.Secret, userid.ID(strconv.FormatInt(u.ID, 10)), "", body.ApprovalMetadata)
	if err != nil {
		writeQRError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, challenge)
}

func (s *Service) handleQRDecline(w http.ResponseWriter, r *http.Request) {
	body, ok := decodeScanBody(w, r)
	if !ok {
		return
	}
	if err := s.qr().Decline(r.Context(), body.ChallengeID, body.Secret); err != nil {
		writeQRError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"success": true})
}
