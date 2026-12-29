package updates

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

const maxChannelBodyBytes = 1 << 20

// Gate wraps a handler with admin session authentication.
type Gate func(http.HandlerFunc) http.HandlerFunc

// Routes registers the admin update endpoints behind gate.
func (s *Service) Routes(mux *http.ServeMux, gate Gate) {
	if gate == nil {
		gate = func(next http.HandlerFunc) http.HandlerFunc { return next }
	}
	mux.HandleFunc("GET /api/admin/update", gate(s.handleStatus))
	mux.HandleFunc("POST /api/admin/update/check", gate(s.handleCheck))
	mux.HandleFunc("POST /api/admin/update", gate(s.handleStart))
	mux.HandleFunc("PUT /api/admin/update/channel", gate(s.handleChannel))
}

func (s *Service) handleStatus(w http.ResponseWriter, r *http.Request) {
	httpx.WriteJSON(w, http.StatusOK, s.Status())
}

func (s *Service) handleCheck(w http.ResponseWriter, r *http.Request) {
	httpx.WriteJSON(w, http.StatusOK, s.Check(r.Context()))
}

func (s *Service) handleStart(w http.ResponseWriter, r *http.Request) {
	status, err := s.Start()
	if err != nil {
		writeUpdateError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusAccepted, status)
}

func (s *Service) handleChannel(w http.ResponseWriter, r *http.Request) {
	body, err := io.ReadAll(io.LimitReader(r.Body, maxChannelBodyBytes+1))
	if err != nil || len(body) > maxChannelBodyBytes {
		writeUpdateJSONError(w, http.StatusBadRequest, "VALIDATION_ERROR", "The request is invalid.")
		return
	}
	var payload struct {
		Channel string `json:"channel"`
	}
	if err := json.Unmarshal(body, &payload); err != nil {
		writeUpdateJSONError(w, http.StatusBadRequest, "VALIDATION_ERROR", "Invalid JSON payload.")
		return
	}
	status, err := s.SetChannel(r.Context(), strings.TrimSpace(payload.Channel))
	if err != nil {
		writeUpdateError(w, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, status)
}

func writeUpdateError(w http.ResponseWriter, err error) {
	var ae *apiError
	if errors.As(err, &ae) {
		writeUpdateJSONError(w, ae.Status, ae.Code, ae.Message)
		return
	}
	writeUpdateJSONError(w, http.StatusInternalServerError, "UPDATE_ERROR", err.Error())
}

func writeUpdateJSONError(w http.ResponseWriter, status int, code, message string) {
	httpx.WriteJSON(w, status, map[string]any{
		"error": map[string]any{
			"code":    code,
			"message": message,
		},
	})
}
