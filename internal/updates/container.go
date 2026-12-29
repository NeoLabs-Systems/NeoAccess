package updates

import (
	"os"
	"regexp"
	"strings"
)

var containerCgroup = regexp.MustCompile(`(?i)docker|podman|kubepods|lxc`)

// DetectContainer reports whether this process runs inside a container (Docker,
// Podman, Kubernetes): the image is the unit of deployment so self-update is disabled.
func DetectContainer(getenv func(string) string) bool {
	if getenv == nil {
		getenv = os.Getenv
	}
	switch strings.ToLower(getenv("NEOACCESS_CONTAINER")) {
	case "1", "true", "yes", "on":
		return true
	}
	if getenv("KUBERNETES_SERVICE_HOST") != "" {
		return true
	}
	if value := getenv("container"); value != "" {
		return value != "host"
	}
	if _, err := os.Stat("/.dockerenv"); err == nil {
		return true
	}
	raw, err := os.ReadFile("/proc/1/cgroup")
	if err != nil {
		return false
	}
	return containerCgroup.Match(raw)
}
