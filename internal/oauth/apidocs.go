package oauth

import (
	"fmt"
	"net/http"
	"strings"

	"github.com/yuin/goldmark"
	"github.com/yuin/goldmark/extension"
)

const backtickMark = "\u00a7"

const placeholderLine = "- Examples use `{{origin}}`. Replace it with the address of your NeoAccess server.\n"

var docsMarkdown = goldmark.New(goldmark.WithExtensions(extension.Table))

const apiDocsTemplate = `# NeoAccess API

NeoAccess is a self-hosted remote access workspace for SSH, SFTP, VNC, Apple Remote Desktop, Proxmox VE, Docker, and JetKVM. External agents and integrations (including NeoAgent) can discover this server, obtain a scoped API key via OAuth 2.0, and manage servers, run SSH commands, and manage command snippets programmatically.

- API base URL: §{{base}}§
- OAuth 2.0 discovery: §GET {{origin}}/.well-known/oauth-authorization-server§
- This document: §GET {{origin}}/api/docs§ (HTML in browsers, Markdown for agents — also at §GET {{origin}}/api/docs.md§ and §GET {{origin}}/llms.txt§)
{{placeholder}}
## Quick start

1. Obtain a scoped NeoAccess API key (§nac_…§): either via OAuth 2.0 below (recommended for agents and apps) or in the web app at §{{origin}}/app/§ → Settings → Connected apps & API.
2. Call §{{base}}/*§ with §Authorization: Bearer $NEOACCESS_KEY§ (or §X-API-Key: $NEOACCESS_KEY§).

§§§bash
# Verify your key and see granted scopes
curl {{base}}/me \
  -H "Authorization: Bearer $NEOACCESS_KEY"

# List servers
curl {{base}}/servers \
  -H "Authorization: Bearer $NEOACCESS_KEY"

# Run a non-interactive SSH command on a server
curl -X POST {{base}}/servers/<server-id>/exec \
  -H "Authorization: Bearer $NEOACCESS_KEY" \
  -H "Content-Type: application/json" \
  -d '{"command": "uname -a", "timeoutSeconds": 30}'
§§§

§§§python
import os, requests

base = "{{base}}"
headers = {"Authorization": f"Bearer {os.environ['NEOACCESS_KEY']}"}

servers = requests.get(f"{base}/servers", headers=headers, timeout=15).json()["servers"]
for srv in servers:
    print(srv["id"], srv["name"], srv["hostname"])

res = requests.post(
    f"{base}/servers/{servers[0]['id']}/exec",
    headers=headers,
    json={"command": "uptime"},
    timeout=35,
).json()
print(res["stdout"])
§§§

## Authentication

Every §/api/v1/*§ request requires a scoped API key (§nac_…§). Both header formats work:

- §Authorization: Bearer nac_…§
- §X-API-Key: nac_…§

Every resource is strictly scoped to the key owner's account. Stored passwords, SSH private keys, passphrases, and API tokens are never returned by the API. Missing, revoked, or expired keys return §401 INVALID_API_KEY§; requests outside the key's granted scopes return §403 INSUFFICIENT_SCOPE§.

## Getting a key from an app or agent (OAuth 2.0)

NeoAccess implements the same OAuth 2.0 contract as NeoRouter so apps and autonomous agents can request access without asking users to copy-paste secrets manually.

- Discovery metadata: §GET {{origin}}/.well-known/oauth-authorization-server§
- Available scopes (space-separated): {{scopes}}

The account owner reviews and can narrow the requested scopes (and set an expiry) on the approval screen at §{{origin}}/app/?connect=…§ before any key is issued.

### Device Flow (RFC 8628 — recommended for CLIs & autonomous agents)

1. Request a device code:

§§§bash
curl -X POST {{origin}}/oauth/device/code \
  -H "Content-Type: application/json" \
  -d '{"client_id": "neoagent", "client_name": "NeoAgent", "scope": "servers:read ssh:exec snippets:read"}'
§§§

Response: §{"device_code", "user_code", "verification_uri", "verification_uri_complete", "expires_in", "interval"}§.

2. Show §verification_uri_complete§ (or §user_code§) to the user so they can approve the request in NeoAccess.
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

Use §access_token§ as the Bearer token against §base_url§.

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

All §/api/v1/*§ endpoints accept and return JSON (with open CORS for browser-based tools).

| Method | Path | Scope | Description |
|---|---|---|---|
| §GET§ | §/api/v1/me§ | any valid key | Authenticated owner profile, key metadata, and granted scopes |
| §GET§ | §/api/v1/servers§ | §servers:read§ | List all servers (without secrets) |
| §POST§ | §/api/v1/servers§ | §servers:write§ | Create a server (§name§, §hostname§, optional §port§, §protocol§, §protocols§, §username§, §groupId§, §tags§, §notes§) |
| §PUT§ | §/api/v1/servers/{id}§ | §servers:write§ | Update a server's fields. Changing the address, port, protocol, username, or §config§ of a server with saved credentials, or setting a §startupCommand§, also needs §ssh:exec§ |
| §DELETE§ | §/api/v1/servers/{id}§ | §servers:write§ | Delete a server |
| §POST§ | §/api/v1/servers/{id}/test§ | §servers:read§ | Check TCP reachability and latency in milliseconds |
| §POST§ | §/api/v1/servers/{id}/exec§ | §ssh:exec§ | Execute an SSH command (§{"command": "...", "timeoutSeconds": 30}§) → §stdout§, §stderr§, §exitCode§, §durationMs§ |
| §GET§ | §/api/v1/groups§ | §servers:read§ | List server folders/groups |
| §POST§ | §/api/v1/groups§ | §servers:write§ | Create a server folder (§{"name": "...", "icon": "..."}§) |
| §GET§ | §/api/v1/snippets§ | §snippets:read§ | List saved command snippets (including optional bound §hostId§) |
| §POST§ | §/api/v1/snippets§ | §snippets:write§ | Create a snippet (§{"name": "...", "command": "...", "description": "...", "tags": [], "hostId": "..."}§) |
| §DELETE§ | §/api/v1/snippets/{id}§ | §snippets:write§ | Delete a snippet |
| §GET§ | §/api/v1/extensions§ | §extensions:read§ | List extensions and enabled status |

## Errors

| Status | Code | Meaning |
|---|---|---|
| 400 | — | Invalid JSON payload or missing required field |
| 401 | §INVALID_API_KEY§ | Missing, malformed, revoked, or expired §nac_…§ key |
| 403 | §INSUFFICIENT_SCOPE§ | Key is valid, but lacks the scope required for this endpoint |
| 404 | — | Resource does not exist or belongs to another user |
| 429 | §too_many_requests§ | OAuth rate limit reached; wait and retry |
| 502 | — | SSH connection or command execution failed (see §error§ / §stderr§) |

## Other endpoints

- §GET {{origin}}/health§: liveness and version, no key needed.
- §GET {{origin}}/ready§: database readiness, no key needed.
- §GET {{origin}}/api/public/status§: public component status summary, no key needed.
- §{{origin}}/api/*§ (outside §/api/v1§): the web app's session-authenticated management API. External integrations should use §/api/v1§.
`

const docsBodyMark = "{{body}}"
const docsBannerMark = "{{banner}}"
const docsIconMark = "{{icon}}"
const docsAltMark = "{{alt}}"

// docsPage follows landing/css/site.css, like NeoRouter's API reference. The
// fonts have two paths because GitHub Pages also serves it one folder deeper.
const docsPage = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>NeoAccess API</title>
  <meta name="description" content="Reference for the NeoAccess OAuth 2.0 and external agent API. Agents: read /api/docs.md or /llms.txt.">
  <link rel="alternate" type="text/markdown" href="{{alt}}">
  <link rel="icon" type="image/png" href="{{icon}}">
  <style>
    @font-face { font-family: Geist; font-weight: 100 900; font-display: swap; src: url("../fonts/geist-variable-latin.woff") format("woff"), url("../../fonts/geist-variable-latin.woff") format("woff"); }
    @font-face { font-family: "Geist Mono"; font-weight: 400; font-display: swap; src: url("../fonts/geist-mono-400-latin.woff") format("woff"), url("../../fonts/geist-mono-400-latin.woff") format("woff"); }
    :root {
      color-scheme: light dark;
      --bg: #f4f1e8; --surface: #fdfcf8; --ink: #1c2117; --ink-2: #49503f; --ink-3: #62685a;
      --line: rgba(28, 33, 23, 0.12); --gold: #b07d2b; --gold-muted: rgba(176, 125, 43, 0.14);
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #0b100d; --surface: #121a15; --ink: #ecefe5; --ink-2: #aeb7a6; --ink-3: #868f7e;
        --line: rgba(224, 240, 224, 0.12); --gold: #e1b052; --gold-muted: rgba(225, 176, 82, 0.14);
      }
    }
    * { box-sizing: border-box; }
    body { margin: 0; background: var(--bg); color: var(--ink); font: 16px/1.65 Geist, system-ui, sans-serif; }
    main { max-width: 860px; margin: 0 auto; padding: 48px 16px 96px; }
    .agents { margin: 0 0 32px; padding: 10px 14px; border: 1px solid var(--line); border-radius: 10px; background: var(--surface); color: var(--ink-2); font-size: 14px; }
    h1, h2, h3 { font-weight: 300; letter-spacing: -0.035em; line-height: 1.15; }
    h1 { font-size: clamp(40px, 6vw, 64px); margin: 0 0 16px; }
    h2 { font-size: 30px; margin: 48px 0 12px; padding-top: 16px; border-top: 1px solid var(--line); }
    h3 { font-size: 19px; font-weight: 500; letter-spacing: -0.01em; margin: 28px 0 8px; }
    a { color: var(--gold); }
    code { font: 0.88em/1.5 "Geist Mono", ui-monospace, monospace; background: var(--gold-muted); padding: 1px 5px; border-radius: 5px; overflow-wrap: anywhere; }
    pre { background: var(--surface); border: 1px solid var(--line); border-radius: 10px; padding: 14px 16px; overflow-x: auto; }
    pre code { background: none; padding: 0; overflow-wrap: normal; }
    .table { overflow-x: auto; }
    table { border-collapse: collapse; width: 100%; font-size: 14px; }
    th, td { text-align: left; vertical-align: top; padding: 8px 10px; border-bottom: 1px solid var(--line); }
    th { color: var(--ink-3); font-weight: 600; }
  </style>
</head>
<body>
  <main>
    <p class="agents">{{banner}}</p>
    {{body}}
  </main>
</body>
</html>
`

// Reference renders the Markdown API & agent guide with the server's public origin.
// When placeholder is true (static site builds), a note tells readers to swap
// the example origin for their own NeoAccess server.
func Reference(origin string, placeholder bool) string {
	origin = strings.TrimRight(strings.TrimSpace(origin), "/")
	base := origin + "/api/v1"
	inCode := make([]string, 0, len(ValidScopes))
	for _, sc := range ValidScopes {
		inCode = append(inCode, "`"+sc+"`")
	}
	placeholderText := ""
	if placeholder {
		placeholderText = strings.ReplaceAll(placeholderLine, "{{origin}}", origin)
	}
	return strings.NewReplacer(
		"{{origin}}", origin,
		"{{base}}", base,
		"{{scopes}}", strings.Join(inCode, ", "),
		"{{placeholder}}", placeholderText,
	).Replace(strings.ReplaceAll(apiDocsTemplate, backtickMark, "`"))
}

// RenderDocsPage converts the Markdown reference into the styled HTML page
// matching NeoRouter's /api/docs experience. When live is true, links point
// to the running server's /api/docs.md and /llms.txt; when false (static site),
// links point to index.md and ../assets/favicon.png.
func RenderDocsPage(markdown string, live bool) (string, error) {
	var rendered strings.Builder
	if err := docsMarkdown.Convert([]byte(markdown), &rendered); err != nil {
		return "", fmt.Errorf("render api docs markdown: %w", err)
	}
	body := strings.ReplaceAll(rendered.String(), "<table>", `<div class="table"><table>`)
	body = strings.ReplaceAll(body, "</table>", "</table></div>")

	banner := `Reading this as an agent? Fetch <a href="index.md">index.md</a> for plain Markdown. A running server serves the same reference at <code>GET /api/docs</code> and <code>GET /llms.txt</code>.`
	icon := "../assets/favicon.png"
	alt := "index.md"
	if live {
		banner = `Reading this as an agent? Fetch <a href="/api/docs.md">/api/docs.md</a> or <a href="/llms.txt">/llms.txt</a> for plain Markdown (or request <code>/api/docs</code> without <code>Accept: text/html</code>).`
		icon = "/favicon.ico"
		alt = "/api/docs.md"
	}

	return strings.NewReplacer(
		docsBodyMark, body,
		docsBannerMark, banner,
		docsIconMark, icon,
		docsAltMark, alt,
	).Replace(docsPage), nil
}

func wantsHTMLDocs(r *http.Request) bool {
	format := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("format")))
	if format == "md" || format == "markdown" || format == "text" {
		return false
	}
	if format == "html" {
		return true
	}
	accept := strings.ToLower(r.Header.Get("Accept"))
	if strings.Contains(accept, "text/markdown") {
		return false
	}
	return strings.Contains(accept, "text/html") || strings.Contains(accept, "application/xhtml+xml")
}

func (s *Service) handleAPIDocs(w http.ResponseWriter, r *http.Request) {
	if openCORS(w, r) {
		return
	}
	w.Header().Set("Vary", "Accept")
	w.Header().Set("Link", `</api/docs.md>; rel="alternate"; type="text/markdown"`)

	md := Reference(s.publicOrigin(r), false)
	if wantsHTMLDocs(r) {
		html, err := RenderDocsPage(md, true)
		if err == nil {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(html))
			return
		}
	}
	w.Header().Set("Content-Type", "text/markdown; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte(md))
}

func (s *Service) handleAPIDocsMarkdown(w http.ResponseWriter, r *http.Request) {
	if openCORS(w, r) {
		return
	}
	w.Header().Set("Content-Type", "text/markdown; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte(Reference(s.publicOrigin(r), false)))
}
