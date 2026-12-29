package updates

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/cli"
	"github.com/NeoLabs-Systems/neolabs-go/cli/release"
)

const blockedContainer = "container"

type AvailableUpdate struct {
	Version *string  `json:"version"`
	Branch  string   `json:"branch"`
	Changes []string `json:"changes"`
}

// Status matches NeoUpdateStatus in neolabs-flutter 1:1.
type Status struct {
	Version       any              `json:"version"`
	Channel       string           `json:"channel"`
	ChannelLabel  string           `json:"channelLabel"`
	SelfUpdate    bool             `json:"selfUpdate"`
	BlockedReason any              `json:"blockedReason"`
	CheckedAt     any              `json:"checkedAt"`
	CheckFailed   bool             `json:"checkFailed"`
	Available     *AvailableUpdate `json:"available"`
	Job           Job              `json:"job"`
}

type lastCheck struct {
	checkedAt *string
	checked   bool
	update    *AvailableUpdate
	channel   string
}

type Service struct {
	DataDir       string
	EnvFile       string
	Version       string
	Getenv        func(string) string
	Log           *slog.Logger
	RunnerCommand []string
	Releases      *release.Client
	Now           func() time.Time

	mu       sync.Mutex
	last     lastCheck
	override string
}

type apiError struct {
	Status  int
	Code    string
	Message string
}

func (e *apiError) Error() string { return e.Message }

func (s *Service) getenv() func(string) string {
	if s.Getenv != nil {
		return s.Getenv
	}
	return os.Getenv
}

func (s *Service) log() *slog.Logger {
	if s.Log != nil {
		return s.Log
	}
	return slog.Default()
}

func (s *Service) now() time.Time {
	if s.Now != nil {
		return s.Now()
	}
	return time.Now()
}

func (s *Service) StatusFile() *StatusFile {
	file := NewStatusFile(filepath.Join(s.DataDir, "update-status.json"))
	file.Now = s.Now
	return file
}

func (s *Service) Channel() string {
	s.mu.Lock()
	override := s.override
	s.mu.Unlock()
	if override != "" {
		return override
	}
	return ReadConfiguredChannel(s.getenv(), s.EnvFile)
}

func (s *Service) InstalledVersion() any {
	if s.Version == "" {
		return nil
	}
	return s.Version
}

func (s *Service) BlockedReason() *string {
	if DetectContainer(s.getenv()) {
		reason := blockedContainer
		return &reason
	}
	return nil
}

func (s *Service) Status() Status {
	channel := s.Channel()
	blocked := s.BlockedReason()

	s.mu.Lock()
	last := s.last
	s.mu.Unlock()

	var checkedAt any
	checkFailed := false
	var available *AvailableUpdate
	if last.channel == channel {
		if last.checkedAt != nil {
			checkedAt = *last.checkedAt
			checkFailed = !last.checked
		}
		available = last.update
	}
	var blockedReason any
	if blocked != nil {
		blockedReason = *blocked
	}
	return Status{
		Version:       s.InstalledVersion(),
		Channel:       channel,
		ChannelLabel:  ChannelLabel(channel),
		SelfUpdate:    blocked == nil,
		BlockedReason: blockedReason,
		CheckedAt:     checkedAt,
		CheckFailed:   checkFailed,
		Available:     available,
		Job:           s.StatusFile().Job(),
	}
}

func (s *Service) Check(ctx context.Context) Status {
	channel := s.Channel()
	if s.BlockedReason() != nil {
		return s.Status()
	}
	client := s.Releases
	if client == nil {
		client = defaultReleaseClient(s.Version)
	}
	ctx, cancel := context.WithTimeout(ctx, checkTimeout)
	defer cancel()
	latest, err := Latest(ctx, client, channel)
	checked := err == nil || cli.CodeOf(err, "") == "SETUP_RUNTIME_NOT_PUBLISHED"
	if !checked {
		s.log().Warn("The update check failed", "error", err)
	}
	var available *AvailableUpdate
	if err == nil && release.CompareVersions(latest, s.Version) > 0 {
		available = &AvailableUpdate{
			Version: &latest,
			Branch:  ChannelBranch(channel),
			Changes: []string{},
		}
	}
	s.mu.Lock()
	if checked || !s.last.checked || s.last.channel != channel {
		checkedAt := isoMillis(s.now())
		s.last = lastCheck{
			checkedAt: &checkedAt,
			checked:   checked,
			update:    available,
			channel:   channel,
		}
	}
	s.mu.Unlock()
	return s.Status()
}

func (s *Service) assertIdle() error {
	if s.BlockedReason() != nil {
		return &apiError{
			Status:  http.StatusConflict,
			Code:    "UPDATE_CONTAINER",
			Message: "NeoAccess runs from a container image. Pull the new image and recreate the container.",
		}
	}
	if s.StatusFile().Read()["state"] == "running" {
		return &apiError{
			Status:  http.StatusConflict,
			Code:    "UPDATE_RUNNING",
			Message: "An update is already running.",
		}
	}
	return nil
}

func (s *Service) Start() (Status, error) {
	if err := s.assertIdle(); err != nil {
		return Status{}, err
	}
	if err := os.MkdirAll(s.DataDir, 0o700); err != nil {
		return Status{}, fmt.Errorf("updates: prepare data dir: %w", err)
	}
	file := s.StatusFile()
	command := s.runnerCommand(s.Channel())
	s.mu.Lock()
	last := s.last
	s.mu.Unlock()
	versionAfter := any(nil)
	changelog := any([]string{})
	if last.update != nil {
		versionAfter = last.update.Version
		changelog = last.update.Changes
	}
	if _, err := file.Write(map[string]any{
		"state": "running", "progress": 1, "phase": "starting", "message": "Starting the update",
		"startedAt": isoMillis(s.now()), "completedAt": nil, "versionBefore": s.InstalledVersion(),
		"versionAfter": versionAfter, "rolledBack": false, "changelog": changelog,
		"logs": []any{}, "runnerPid": os.Getpid(),
	}); err != nil {
		return Status{}, err
	}

	logPath := filepath.Join(s.DataDir, "update.log")
	output, err := os.OpenFile(logPath, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
	if err != nil {
		return Status{}, fmt.Errorf("updates: open update log: %w", err)
	}
	defer output.Close()

	cmd := exec.Command(command[0], command[1:]...)
	cmd.Stdout = output
	cmd.Stderr = output
	cmd.Stdin = nil
	detach(cmd)
	if err := cmd.Start(); err != nil {
		_, _ = file.Write(map[string]any{
			"state": "failed", "phase": "failed", "runnerPid": nil, "completedAt": isoMillis(s.now()),
			"message": "The update could not start: " + err.Error(),
		})
		s.log().Error("The update runner could not start", "error", err)
		return Status{}, fmt.Errorf("updates: start update runner: %w", err)
	}
	pid := cmd.Process.Pid
	if _, err := file.Write(map[string]any{"runnerPid": pid}); err != nil {
		return Status{}, err
	}
	_ = cmd.Process.Release()
	s.log().Info("Update started", "runner", command[0], "pid", pid)
	return s.Status(), nil
}

func (s *Service) runnerCommand(channel string) []string {
	command := s.RunnerCommand
	if len(command) == 0 {
		exe, err := os.Executable()
		if err != nil {
			exe = "neoaccess"
		}
		command = []string{exe, "update"}
	}
	command = append(command[:len(command):len(command)], channel)
	if runtime.GOOS == "linux" && s.getenv()("INVOCATION_ID") != "" {
		wrapped := []string{"systemd-run", "--user", "--scope", "--quiet", "--collect"}
		return append(wrapped, command...)
	}
	return command
}

func (s *Service) SetChannel(ctx context.Context, requested string) (Status, error) {
	if err := s.assertIdle(); err != nil {
		return Status{}, err
	}
	channel := ParseChannel(requested)
	if channel == "" {
		return Status{}, &apiError{
			Status:  http.StatusBadRequest,
			Code:    "INVALID_CHANNEL",
			Message: `The release channel must be "stable" or "beta".`,
		}
	}
	if _, err := WriteChannelToEnvFile(channel, s.EnvFile); err != nil {
		return Status{}, fmt.Errorf("updates: store release channel: %w", err)
	}
	s.mu.Lock()
	s.override = channel
	s.mu.Unlock()
	return s.Check(ctx), nil
}
