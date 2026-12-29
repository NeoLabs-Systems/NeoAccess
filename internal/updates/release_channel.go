package updates

import (
	"github.com/NeoLabs-Systems/neolabs-go/cli/envfile"
	"github.com/NeoLabs-Systems/neolabs-go/cli/release"
)

const (
	// DefaultChannel is the release channel followed until configured otherwise.
	DefaultChannel = release.Stable
	// ChannelEnvKey is the .env key storing the configured release channel.
	ChannelEnvKey = "NEOACCESS_RELEASE_CHANNEL"
)

func ParseChannel(value string) string { return release.ParseChannel(value) }

func NormalizeChannel(value string) string {
	if ch := ParseChannel(value); ch != "" {
		return ch
	}
	return DefaultChannel
}

func ChannelLabel(channel string) string {
	return release.ChannelLabel(NormalizeChannel(channel))
}

func ChannelBranch(channel string) string {
	if NormalizeChannel(channel) == release.Stable {
		return "main"
	}
	return "beta"
}

func ReadChannelFromEnvFile(path string) string {
	if path == "" {
		return DefaultChannel
	}
	values, err := envfile.Load(path)
	if err != nil {
		return DefaultChannel
	}
	return NormalizeChannel(values[ChannelEnvKey])
}

func ReadConfiguredChannel(getenv func(string) string, envFile string) string {
	if getenv != nil {
		if value := getenv(ChannelEnvKey); value != "" {
			return NormalizeChannel(value)
		}
	}
	return ReadChannelFromEnvFile(envFile)
}

func WriteChannelToEnvFile(channel, envFile string) (string, error) {
	normalized := ParseChannel(channel)
	if normalized == "" {
		return "", &ChannelError{Message: `Release channel must be "stable" or "beta".`}
	}
	if envFile == "" {
		return normalized, nil
	}
	if err := envfile.Upsert(envFile, ChannelEnvKey, normalized); err != nil {
		return "", err
	}
	return normalized, nil
}

type ChannelError struct{ Message string }

func (e *ChannelError) Error() string { return e.Message }
