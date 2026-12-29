package assistant

import (
	"context"
	"errors"

	"github.com/NeoLabs-Systems/neolabs-go/agent"
	"github.com/NeoLabs-Systems/neolabs-go/llm"
	"github.com/NeoLabs-Systems/neolabs-go/llm/openaichat"
	"github.com/NeoLabs-Systems/neolabs-go/llm/transport"
	"github.com/NeoLabs-Systems/neolabs-go/neorouter"
)

type routerModel struct {
	provider *openaichat.Provider
	modelID  string
}

func newRouterModel(conn *neorouter.Connection, modelID string, trusted bool, cache *openaichat.Cache) agent.Model {
	if conn == nil {
		return errModel{err: errors.New("NeoRouter is not connected. Ask an admin to connect NeoRouter under Admin > AI, or connect your own in Settings > AI.")}
	}
	if modelID == "" {
		modelID = defaultModel
	}
	p := openaichat.NewNeoRouter(transport.Config{
		BaseURL:        conn.APIBase,
		APIKey:         conn.APIKey,
		TrustedBaseURL: trusted,
	}, cache)
	return &routerModel{provider: p, modelID: modelID}
}

func (m *routerModel) Chat(ctx context.Context, msgs []llm.Message, tools []llm.Tool) (*llm.Result, error) {
	return m.provider.Chat(ctx, msgs, tools, llm.Options{
		Model:     m.modelID,
		MaxTokens: 2048,
	})
}

type errModel struct {
	err error
}

func (e errModel) Chat(_ context.Context, _ []llm.Message, _ []llm.Tool) (*llm.Result, error) {
	return nil, e.err
}
