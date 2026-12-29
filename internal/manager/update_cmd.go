package manager

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/config"
	"github.com/NeoLabs-Systems/neoaccess/internal/updates"
	"github.com/NeoLabs-Systems/neolabs-go/cli"
	"github.com/NeoLabs-Systems/neolabs-go/cli/release"
	"github.com/NeoLabs-Systems/neolabs-go/ssrf"
)

func runChannel(u *cli.UI, version string, args []string) error {
	cfg, err := config.Load(version)
	if err != nil {
		return err
	}
	if len(args) == 0 {
		ch := updates.ReadConfiguredChannel(os.Getenv, cfg.EnvFile)
		u.Title("NeoAccess release channel", "")
		u.Item("info", "Current channel", updates.ChannelLabel(ch)+" ("+ch+")")
		return nil
	}
	ch, err := updates.WriteChannelToEnvFile(args[0], cfg.EnvFile)
	if err != nil {
		return err
	}
	u.Item("ok", "Release channel set to "+updates.ChannelLabel(ch), cfg.EnvFile)
	return nil
}

func runUpdate(ctx context.Context, u *cli.UI, version string, args []string) error {
	cfg, err := config.Load(version)
	if err != nil {
		return err
	}
	checkOnly := hasFlag(args, "--check") || hasFlag(args, "-c")
	channel := updates.ReadConfiguredChannel(os.Getenv, cfg.EnvFile)
	for _, a := range args {
		if ch := updates.ParseChannel(a); ch != "" {
			channel = ch
		}
	}

	svc := &updates.Service{
		DataDir: cfg.DataDir,
		EnvFile: cfg.EnvFile,
		Version: version,
	}
	statusFile := svc.StatusFile()

	if updates.DetectContainer(os.Getenv) {
		msg := "NeoAccess runs inside a container. Pull the latest ghcr.io/neolabs-systems/neoaccess image and recreate the container."
		u.Item("warn", "Container install", msg)
		return nil
	}

	u.Title("NeoAccess update", "Channel: "+updates.ChannelLabel(channel)+" · Installed: "+version)

	client := &release.Client{
		HTTP:      ssrf.NewClient(ssrf.Options{Timeout: 30 * time.Second}),
		UserAgent: "NeoAccess " + version,
	}
	rel, err := client.ResolveRelease(ctx, updates.Repo, channel, updates.AssetPrefix)
	if err != nil {
		if !checkOnly {
			_, _ = statusFile.Write(map[string]any{
				"state":       "failed",
				"phase":       "failed",
				"progress":    100,
				"message":     "Could not reach GitHub Releases: " + err.Error(),
				"completedAt": time.Now().UTC().Format("2006-01-02T15:04:05.000Z"),
				"runnerPid":   nil,
			})
		}
		return fmt.Errorf("check for updates: %w", err)
	}
	latest := strings.TrimPrefix(rel.Tag, "v")
	if release.CompareVersions(latest, version) <= 0 {
		u.Item("ok", "Already up to date", "Installed "+version+" (latest "+latest+")")
		if !checkOnly {
			_, _ = statusFile.Write(map[string]any{
				"state":         "completed",
				"phase":         "completed",
				"progress":      100,
				"message":       "Already on the newest release (" + version + ").",
				"versionBefore": version,
				"versionAfter":  latest,
				"completedAt":   time.Now().UTC().Format("2006-01-02T15:04:05.000Z"),
				"runnerPid":     nil,
			})
		}
		return nil
	}

	if checkOnly {
		u.Item("info", "Update available", version+" -> "+latest+" ("+updates.ChannelLabel(channel)+")")
		return nil
	}

	assetName := cliAssetName()
	assetURL := rel.Assets[assetName]
	if assetURL == "" {
		errMsg := fmt.Sprintf("Release %s does not include binary asset %s", rel.Tag, assetName)
		_, _ = statusFile.Write(map[string]any{
			"state":       "failed",
			"phase":       "failed",
			"progress":    100,
			"message":     errMsg,
			"completedAt": time.Now().UTC().Format("2006-01-02T15:04:05.000Z"),
			"runnerPid":   nil,
		})
		return fmt.Errorf("%s", errMsg)
	}

	_, _ = statusFile.Write(map[string]any{
		"state":         "running",
		"phase":         "downloading",
		"progress":      35,
		"message":       "Downloading NeoAccess " + latest + "…",
		"versionBefore": version,
		"versionAfter":  latest,
		"runnerPid":     os.Getpid(),
	})
	_, _ = statusFile.AppendLog("Downloading " + assetName + " from " + rel.Tag)

	exe, err := os.Executable()
	if err != nil {
		return fmt.Errorf("locate executable: %w", err)
	}
	exe, _ = filepath.EvalSymlinks(exe)
	tmpBin := exe + ".new"

	data, err := client.Fetch(ctx, assetURL, 128<<20)
	if err != nil {
		_, _ = statusFile.Write(map[string]any{
			"state":       "failed",
			"phase":       "failed",
			"progress":    100,
			"message":     "Download failed: " + err.Error(),
			"completedAt": time.Now().UTC().Format("2006-01-02T15:04:05.000Z"),
			"runnerPid":   nil,
		})
		return fmt.Errorf("download update: %w", err)
	}
	if err := os.WriteFile(tmpBin, data, 0o755); err != nil {
		return fmt.Errorf("write new binary: %w", err)
	}

	_, _ = statusFile.Write(map[string]any{
		"state":    "running",
		"phase":    "installing",
		"progress": 80,
		"message":  "Replacing server binary…",
	})
	backupBin := exe + ".prev"
	_ = os.Remove(backupBin)
	if err := os.Rename(exe, backupBin); err != nil {
		_ = os.Remove(tmpBin)
		return fmt.Errorf("backup previous binary: %w", err)
	}
	if err := os.Rename(tmpBin, exe); err != nil {
		_ = os.Rename(backupBin, exe)
		return fmt.Errorf("install new binary: %w", err)
	}
	_ = os.Remove(backupBin)

	_, _ = statusFile.AppendLog("Installed NeoAccess " + latest)
	_, _ = statusFile.Write(map[string]any{
		"state":         "completed",
		"phase":         "completed",
		"progress":      100,
		"message":       "Updated to NeoAccess " + latest + ". Restart the service to run the new version.",
		"versionBefore": version,
		"versionAfter":  latest,
		"completedAt":   time.Now().UTC().Format("2006-01-02T15:04:05.000Z"),
		"runnerPid":     nil,
	})
	u.Item("ok", "Updated NeoAccess", version+" -> "+latest)
	return nil
}

func cliAssetName() string {
	osName := runtime.GOOS
	if osName == "darwin" {
		osName = "macos"
	}
	arch := runtime.GOARCH
	if arch == "amd64" {
		arch = "x64"
	}
	ext := ""
	if runtime.GOOS == "windows" {
		ext = ".exe"
	}
	return fmt.Sprintf("neoaccess-cli-%s-%s%s", osName, arch, ext)
}
