package manager

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/config"
	"github.com/NeoLabs-Systems/neolabs-go/cli"
	"github.com/NeoLabs-Systems/neolabs-go/cli/service"
)

func servicePlatform() string {
	switch runtime.GOOS {
	case "darwin":
		return "macos"
	case "linux":
		return "linux"
	case "windows":
		return "windows"
	default:
		return runtime.GOOS
	}
}

func newServiceManager(version string) (*service.Manager, error) {
	cfg, err := config.Load(version)
	if err != nil {
		return nil, err
	}
	exe, err := os.Executable()
	if err != nil {
		return nil, fmt.Errorf("resolve executable: %w", err)
	}
	logDir := filepath.Join(cfg.DataDir, "logs")
	_ = os.MkdirAll(logDir, 0o700)

	spec := service.Spec{
		Label:       "systems.neolabs.neoaccess",
		Name:        "neoaccess",
		TaskName:    "NeoAccess",
		Description: "NeoAccess remote access control surface",
		Program:     exe,
		Args:        []string{"serve"},
		WorkDir:     cfg.DataDir,
		EnvFile:     cfg.EnvFile,
		LogDir:      logDir,
		LogName:     "neoaccess",
		PIDFile:     filepath.Join(cfg.DataDir, "neoaccess.pid"),
		StopTimeout: 10 * time.Second,
	}
	return service.New(spec, servicePlatform())
}

func runService(u *cli.UI, version string, args []string) error {
	if len(args) == 0 {
		u.Title("NeoAccess Service", "Manage the per-user background service (systemd / launchd / Windows Task).")
		u.Print("  " + cli.PadEnd("neoaccess service install", 34) + "  " + u.Muted("Install and start the background service"))
		u.Print("  " + cli.PadEnd("neoaccess service uninstall", 34) + "  " + u.Muted("Stop and remove the background service"))
		u.Print("  " + cli.PadEnd("neoaccess service start", 34) + "  " + u.Muted("Start the installed service"))
		u.Print("  " + cli.PadEnd("neoaccess service stop", 34) + "  " + u.Muted("Stop the running service"))
		u.Print("  " + cli.PadEnd("neoaccess service restart", 34) + "  " + u.Muted("Restart the background service"))
		u.Print("  " + cli.PadEnd("neoaccess service status", 34) + "  " + u.Muted("Show whether the service is installed and active"))
		u.Blank()
		return nil
	}

	mgr, err := newServiceManager(version)
	if err != nil {
		return err
	}

	sub := strings.ToLower(strings.TrimSpace(args[0]))
	switch sub {
	case "install":
		if err := mgr.Install(); err != nil {
			return err
		}
		u.OK("NeoAccess background service installed and started.")
		return nil
	case "uninstall", "remove":
		mgr.Uninstall()
		u.OK("NeoAccess background service removed.")
		return nil
	case "start":
		if err := mgr.Launch(); err != nil {
			return err
		}
		u.OK("NeoAccess service started.")
		return nil
	case "stop":
		mgr.Stop()
		u.OK("NeoAccess service stopped.")
		return nil
	case "restart":
		mgr.Stop()
		if err := mgr.Launch(); err != nil {
			return err
		}
		u.OK("NeoAccess service restarted.")
		return nil
	case "status":
		installed := mgr.Installed()
		active := mgr.Active()
		u.Title("NeoAccess Service", "Background service status ("+mgr.Platform+")")
		u.Print("  Installed: " + fmt.Sprintf("%v", installed))
		u.Print("  Active:    " + fmt.Sprintf("%v", active))
		u.Blank()
		return nil
	default:
		return fmt.Errorf("unknown service action %q (use install, uninstall, start, stop, restart, status)", sub)
	}
}
