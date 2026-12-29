// Package recorder implements the Session Recorder extension for NeoAccess.
// When enabled, it records SSH terminal output streams and VNC/ARD session
// lifecycle events per user, storing timestamped frames in SQLite for later
// interactive playback.
package recorder

import (
	"context"
	"encoding/json"
	"net/http"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/google/uuid"
)

const (
	ExtensionID      = "session-recorder"
	maxRecordingSize = 2 << 20 // 2 MiB safety cap per recording
)

// Frame is a single timestamped output event for asciicast-style replay.
type Frame struct {
	OffsetMs int64  `json:"t"`
	Stream   string `json:"s,omitempty"` // "o" (stdout), "e" (stderr), "m" (meta/vnc)
	Data     string `json:"d"`
}

// RecordingSummary is returned in list responses without the full event payload.
type RecordingSummary struct {
	ID         string `json:"id"`
	HostID     string `json:"hostId"`
	HostName   string `json:"hostName"`
	Protocol   string `json:"protocol"`
	Cols       int    `json:"cols"`
	Rows       int    `json:"rows"`
	StartedAt  string `json:"startedAt"`
	EndedAt    string `json:"endedAt"`
	DurationMs int64  `json:"durationMs"`
	EventCount int    `json:"eventCount"`
	SizeBytes  int    `json:"sizeBytes"`
}

// RecordingDetail includes all timestamped frames for playback.
type RecordingDetail struct {
	RecordingSummary
	Events []Frame `json:"events"`
}

type activeBuffer struct {
	id        string
	userID    int64
	hostID    string
	hostName  string
	protocol  string
	cols      int
	rows      int
	startedAt time.Time
	sizeBytes int
	frames    []Frame
}

// Extension implements extensions.Extension for Session Recording.
type Extension struct {
	db *dbx.DB

	mu     sync.Mutex
	active map[string]*activeBuffer
}

// New creates a Session Recorder extension.
func New(db *dbx.DB) *Extension {
	return &Extension{
		db:     db,
		active: make(map[string]*activeBuffer),
	}
}

func (e *Extension) Manifest() extensions.Manifest {
	return extensions.Manifest{
		ID:             ExtensionID,
		Name:           "Session Recorder",
		Description:    "Records SSH terminal sessions and VNC/ARD activity for timestamped audit replay.",
		Category:       "recording",
		Version:        "1.0.0",
		Author:         "NeoLabs",
		Icon:           "videocam",
		HasWorkspace:   true,
		WorkspaceLabel: "Recordings",
		WorkspaceIcon:  "video_library",
		DefaultEnabled: false,
		Capabilities:   []string{"ssh.record", "vnc.record", "replay.player"},
		ConfigSchema: []extensions.ConfigField{
			{
				Key:          "recordSsh",
				Label:        "Record SSH sessions",
				Description:  "Capture timestamped terminal output for SSH and Proxmox consoles.",
				Type:         "bool",
				DefaultValue: true,
			},
			{
				Key:          "recordVnc",
				Label:        "Record VNC / ARD sessions",
				Description:  "Log VNC and Apple Remote Desktop session timelines and metadata.",
				Type:         "bool",
				DefaultValue: true,
			},
			{
				Key:          "maxRecordings",
				Label:        "Retention limit",
				Description:  "Maximum number of recordings kept per account (oldest pruned first).",
				Type:         "int",
				DefaultValue: 50,
			},
		},
	}
}

func (e *Extension) RegisterRoutes(mux *http.ServeMux, authSvc *auth.Service, _ *extensions.Registry) {
	mux.HandleFunc("GET /api/extensions/session-recorder/recordings", authSvc.RequireAuth(e.handleList))
	mux.HandleFunc("GET /api/extensions/session-recorder/recordings/{id}", authSvc.RequireAuth(e.handleGet))
	mux.HandleFunc("DELETE /api/extensions/session-recorder/recordings/{id}", authSvc.RequireAuth(e.handleDelete))
}

func (e *Extension) OnSessionStart(_ context.Context, cfg map[string]any, ev extensions.SessionEvent) {
	if ev.Protocol == "ssh" && !boolCfg(cfg, "recordSsh", true) {
		return
	}
	if (ev.Protocol == "vnc" || ev.Protocol == "ard") && !boolCfg(cfg, "recordVnc", true) {
		return
	}
	cols := ev.Cols
	if cols <= 0 {
		cols = 100
	}
	rows := ev.Rows
	if rows <= 0 {
		rows = 32
	}
	buf := &activeBuffer{
		id:        uuid.NewString(),
		userID:    ev.UserID,
		hostID:    ev.HostID,
		hostName:  ev.HostName,
		protocol:  ev.Protocol,
		cols:      cols,
		rows:      rows,
		startedAt: ev.Timestamp,
		frames:    make([]Frame, 0, 64),
	}
	if ev.Protocol == "vnc" || ev.Protocol == "ard" {
		buf.frames = append(buf.frames, Frame{
			OffsetMs: 0,
			Stream:   "m",
			Data:     "[VNC/ARD session started on " + ev.HostName + "]\r\n",
		})
	}
	e.mu.Lock()
	e.active[ev.SessionID] = buf
	e.mu.Unlock()
}

func (e *Extension) OnSessionChunk(_ context.Context, _ map[string]any, ev extensions.ChunkEvent) {
	if len(ev.Data) == 0 {
		return
	}
	e.mu.Lock()
	buf, ok := e.active[ev.SessionID]
	if !ok || buf.sizeBytes >= maxRecordingSize {
		e.mu.Unlock()
		return
	}
	chunk := ev.Data
	if buf.sizeBytes+len(chunk) > maxRecordingSize {
		chunk = chunk[:maxRecordingSize-buf.sizeBytes]
	}
	stream := "o"
	if ev.Stream == "stderr" {
		stream = "e"
	} else if ev.Stream == "frame" {
		stream = "m"
	}
	offset := ev.Timestamp.Sub(buf.startedAt).Milliseconds()
	if offset < 0 {
		offset = 0
	}
	buf.frames = append(buf.frames, Frame{
		OffsetMs: offset,
		Stream:   stream,
		Data:     string(chunk),
	})
	buf.sizeBytes += len(chunk)
	e.mu.Unlock()
}

func (e *Extension) OnSessionEnd(ctx context.Context, cfg map[string]any, ev extensions.SessionEvent) {
	e.mu.Lock()
	buf, ok := e.active[ev.SessionID]
	if ok {
		delete(e.active, ev.SessionID)
	}
	e.mu.Unlock()
	if !ok {
		return
	}

	duration := ev.Timestamp.Sub(buf.startedAt).Milliseconds()
	if duration < 0 {
		duration = 0
	}
	if buf.protocol == "vnc" || buf.protocol == "ard" {
		buf.frames = append(buf.frames, Frame{
			OffsetMs: duration,
			Stream:   "m",
			Data:     "[VNC/ARD session ended]\r\n",
		})
	}

	raw, err := json.Marshal(buf.frames)
	if err != nil {
		return
	}
	_, _ = e.db.W.ExecContext(ctx,
		`INSERT INTO session_recordings
		 (id, user_id, host_id, host_name, protocol, cols, rows, started_at, ended_at, duration_ms, event_count, size_bytes, events_json)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		buf.id, buf.userID, buf.hostID, buf.hostName, buf.protocol,
		buf.cols, buf.rows,
		buf.startedAt.UTC().Format(time.RFC3339),
		ev.Timestamp.UTC().Format(time.RFC3339),
		duration, len(buf.frames), len(raw), string(raw),
	)

	// Enforce per-user retention limit safely.
	limit := intCfg(cfg, "maxRecordings", 50)
	if limit > 0 {
		_, _ = e.db.W.ExecContext(ctx,
			`DELETE FROM session_recordings
			 WHERE user_id = ? AND id NOT IN (
			   SELECT id FROM session_recordings WHERE user_id = ? ORDER BY started_at DESC LIMIT ?
			 )`,
			buf.userID, buf.userID, limit,
		)
	}
}

func (e *Extension) handleList(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	rows, err := e.db.R.QueryContext(r.Context(),
		`SELECT id, host_id, host_name, protocol, cols, rows, started_at, ended_at, duration_ms, event_count, size_bytes
		 FROM session_recordings WHERE user_id = ? ORDER BY started_at DESC LIMIT 100`,
		u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to load recordings")
		return
	}
	defer rows.Close()

	list := make([]RecordingSummary, 0)
	for rows.Next() {
		var s RecordingSummary
		if rows.Scan(&s.ID, &s.HostID, &s.HostName, &s.Protocol, &s.Cols, &s.Rows, &s.StartedAt, &s.EndedAt, &s.DurationMs, &s.EventCount, &s.SizeBytes) == nil {
			list = append(list, s)
		}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"recordings": list})
}

func (e *Extension) handleGet(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	var d RecordingDetail
	var raw string
	err := e.db.R.QueryRowContext(r.Context(),
		`SELECT id, host_id, host_name, protocol, cols, rows, started_at, ended_at, duration_ms, event_count, size_bytes, events_json
		 FROM session_recordings WHERE id = ? AND user_id = ?`,
		id, u.ID,
	).Scan(&d.ID, &d.HostID, &d.HostName, &d.Protocol, &d.Cols, &d.Rows, &d.StartedAt, &d.EndedAt, &d.DurationMs, &d.EventCount, &d.SizeBytes, &raw)
	if err != nil {
		httpx.ErrorCode(w, http.StatusNotFound, "Recording not found", "NOT_FOUND")
		return
	}
	_ = json.Unmarshal([]byte(raw), &d.Events)
	if d.Events == nil {
		d.Events = []Frame{}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"recording": d})
}

func (e *Extension) handleDelete(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	id := r.PathValue("id")
	res, err := e.db.W.ExecContext(r.Context(),
		`DELETE FROM session_recordings WHERE id = ? AND user_id = ?`, id, u.ID,
	)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Failed to delete recording")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		httpx.ErrorCode(w, http.StatusNotFound, "Recording not found", "NOT_FOUND")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func boolCfg(cfg map[string]any, key string, fallback bool) bool {
	if v, ok := cfg[key].(bool); ok {
		return v
	}
	return fallback
}

func intCfg(cfg map[string]any, key string, fallback int) int {
	switch v := cfg[key].(type) {
	case float64:
		return int(v)
	case int:
		return v
	}
	return fallback
}
