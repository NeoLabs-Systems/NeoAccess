package oauth

import (
	"net/http"
	"strings"
)

const backtickMark = "\u00a7"

const apiDocsTemplate = `# NeoAccess API

NeoAccess is a self-hosted remote access workspace for SSH, SFTP, VNC, Apple Remote Desktop, Proxmox VE, Docker, and JetKVM. External agents and integrations (including NeoAgent) can discover this server, obtain a scoped API key via OAuth 2.0, and manage servers, run SSH commands, and manage snippets programmatically.

- Base URL: §{{base}}§
- OAuth Discovery: §GET {{origin}}/.well-known/oauth-authorization-server§
- This document: §GET {{origin}}/api/docs§ (also at §GET {{origin}}/llms.txt§)

## Quick start

1. Obtain a scoped NeoAccess API key (§nac_…§): either via OAuth 2.0 below (recommended for agents and apps) or in the web app at §{{origin}}/app/§ → Settings → Connected Apps & API.
2. Call §{{base}}/*§ with §Authorization: Bearer $NEOACCESS_KEY§ (or §X-API-Key: $NEOACCESS_KEY§).

§§§bash
curl {{base}}/servers \
  -H "Authorization: Bearer $NEOACCESS_KEY"
§§§

§§§bash
curl -X POST {{base}}/servers/<server-id>/exec \
  -H "Authorization: Bearer $NEOACCESS_KEY" \
  -H "Content-Type: application/json" \
  -d '{"command": "uname -a"}'
§§§

## Getting a key from an app or agent (OAuth 2.0)

NeoAccess implements the same OAuth 2.0 contract as NeoRouter.

- Discovery metadata: §GET {{origin}}/.well-known/oauth-authorization-server§
- Available scopes (space-separated): {{scopes}}

The account owner reviews and can narrow the requested scopes on the approval screen at §{{origin}}/app/?connect=…§ before any key is issued.

### Device Flow (RFC 8628 — recommended for CLI tools & autonomous agents)

1. Request a device code:

§§§bash
curl -X POST {{origin}}/oauth/device/code \
  -H "Content-Type: application/json" \
  -d '{"client_id": "neoagent", "client_name": "NeoAgent", "scope": "servers:read ssh:exec snippets:read"}'
§§§

Response: §{"device_code", "user_code", "verification_uri", "verification_uri_complete", "expires_in", "interval"}§.

2. Show §verification_uri_complete§ (or §user_code§) to the user so they can approve in NeoAccess.
3. Poll §POST {{origin}}/oauth/token§ every §interval§ seconds:

§§§bash
curl -X POST {{origin}}/oauth/token \
  -H "Content-Type: application/json" \
  -d '{"grant_type": "urn:ietf:params:oauth:grant-type:device_code", "device_code": "<device_code>", "client_id": "neoagent"}'
§§§

- §authorization_pending§: keep waiting
- §slow_down§: add 5 seconds to the poll interval
- §access_denied§ / §expired_token§: stop

### Authorization Code + PKCE (S256 — for web & desktop apps)

1. Open §{{origin}}/oauth/authorize?response_type=code&client_id=…&redirect_uri=…&code_challenge=…&code_challenge_method=S256&scope=servers:read+ssh:exec&state=…§ in the user's browser.
2. Exchange the returned §code§ at §POST {{origin}}/oauth/token§ with §grant_type=authorization_code§, §code§, §client_id§, §redirect_uri§, and §code_verifier§.

Both flows return:

§§§json
{
  "access_token": "nac_…",
  "token_type": "Bearer",
  "scope": "servers:read ssh:exec",
  "base_url": "{{base}}",
  "key_id": "…"
}
§§§

## Scopes

| Scope | Grants |
|---|---|
| §servers:read§ | List servers and folders, test server TCP reachability |
| §servers:write§ | Create, update, and delete servers and folders |
| §ssh:exec§ | Run non-interactive SSH commands on the owner's servers |
| §snippets:read§ | List saved command snippets |
| §snippets:write§ | Create and delete command snippets |
| §extensions:read§ | List installed extensions and their enabled state |

## Endpoints

All §/api/v1/*§ endpoints require §Authorization: Bearer nac_…§ or §X-API-Key: nac_…§. Every resource is strictly scoped to the key's owner; passwords and private keys are never returned.

| Method | Path | Scope | Description |
|---|---|---|---|
| §GET§ | §/api/v1/me§ | any valid key | Authenticated owner profile, key metadata, and granted scopes |
| §GET§ | §/api/v1/servers§ | §servers:read§ | List all servers (without secrets) |
| §POST§ | §/api/v1/servers§ | §servers:write§ | Create a server (§name§, §hostname§, optional §port§, §protocol§, §protocols§, §username§, §groupId§, §tags§, §notes§) |
| §PUT§ | §/api/v1/servers/{id}§ | §servers:write§ | Update a server's fields |
| §DELETE§ | §/api/v1/servers/{id}§ | §servers:write§ | Delete a server |
| §POST§ | §/api/v1/servers/{id}/test§ | §servers:read§ | Check TCP reachability and latency in milliseconds |
| §POST§ | §/api/v1/servers/{id}/exec§ | §ssh:exec§ | Execute an SSH command (§{"command": "...", "timeoutSeconds": 30}§) → §stdout§, §stderr§, §exitCode§, §durationMs§ |
| §GET§ | §/api/v1/groups§ | §servers:read§ | List server folders/groups |
| §POST§ | §/api/v1/groups§ | §servers:write§ | Create a server folder (§{"name": "...", "icon": "..."}§) |
| §GET§ | §/api/v1/snippets§ | §snippets:read§ | List saved command snippets |
| §POST§ | §/api/v1/snippets§ | §snippets:write§ | Create a snippet (§{"name": "...", "command": "...", "description": "...", "tags": []}§) |
| §DELETE§ | §/api/v1/snippets/{id}§ | §snippets:write§ | Delete a snippet |
| §GET§ | §/api/v1/extensions§ | §extensions:read§ | List extensions and enabled status |

## Errors

- §401 INVALID_API_KEY§ — missing, revoked, or expired key.
- §403 INSUFFICIENT_SCOPE§ — valid key, but missing the required scope for that endpoint.
- §404§ — resource does not exist or belongs to another user.
`

// Reference renders the Markdown API & agent guide with the server's public origin.
func Reference(origin string) string {
	origin = strings.TrimRight(strings.TrimSpace(origin), "/")
	base := origin + "/api/v1"
	inCode := make([]string, 0, len(ValidScopes))
	for _, sc := range ValidScopes {
		inCode = append(inCode, "`"+sc+"`")
	}
	return strings.NewReplacer(
		"{{origin}}", origin,
		"{{base}}", base,
		"{{scopes}}", strings.Join(inCode, ", "),
	).Replace(strings.ReplaceAll(apiDocsTemplate, backtickMark, "`"))
}

func (s *Service) handleAPIDocs(w http.ResponseWriter, r *http.Request) {
	if openCORS(w, r) {
		return
	}
	w.Header().Set("Content-Type", "text/markdown; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte(Reference(s.publicOrigin(r))))
}
