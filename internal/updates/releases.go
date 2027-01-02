package updates

import (
	"context"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/cli/release"
	"github.com/NeoLabs-Systems/neolabs-go/ssrf"
)

const (
	// Repo is the public GitHub repository where NeoAccess releases are published.
	Repo = "NeoLabs-Systems/NeoAccess"
	// AssetPrefix matches NeoAccess server/runtime release assets.
	AssetPrefix = "neoaccess-cli-"

	checkTimeout = 20 * time.Second
)

// Latest returns the newest published release version for the requested channel.
func Latest(ctx context.Context, client *release.Client, channel string) (string, error) {
	rel, err := client.ResolveRelease(ctx, Repo, channel, AssetPrefix)
	if err != nil {
		return "", err
	}
	return strings.TrimPrefix(rel.Tag, "v"), nil
}

func (s *Service) releaseClient() *release.Client {
	if s.Releases != nil {
		return s.Releases
	}
	return &release.Client{
		HTTP:      ssrf.NewClient(ssrf.Options{Timeout: checkTimeout}),
		UserAgent: "NeoAccess " + s.Version,
	}
}
