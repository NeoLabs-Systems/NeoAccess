<p align="center">
  <img src="flutter_app/assets/branding/logo.svg" alt="NeoAccess" width="84" height="84">
</p>

<h1 align="center">NeoAccess</h1>

<p align="center"><strong>Every server. One workspace.</strong></p>

<p align="center">
  Self-hosted remote control for SSH, VNC, Apple Remote Desktop, Proxmox VE and IP-KVM.<br>
  One Go binary, one SQLite database, every credential encrypted.
</p>

<p align="center">
  <a href="https://github.com/NeoLabs-Systems/NeoAccess/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/NeoLabs-Systems/NeoAccess?style=flat-square&label=release&color=111827&include_prereleases"></a>
  <a href="https://github.com/NeoLabs-Systems/NeoAccess/actions/workflows/ci.yml"><img alt="CI status" src="https://img.shields.io/github/actions/workflow/status/NeoLabs-Systems/NeoAccess/ci.yml?branch=main&style=flat-square&label=CI"></a>
  <a href="LICENSE"><img alt="AGPL-3.0 license" src="https://img.shields.io/badge/license-AGPL--3.0-a855f7?style=flat-square"></a>
  <a href="https://go.dev"><img alt="Go 1.27 single binary" src="https://img.shields.io/badge/go-1.27-00ADD8?style=flat-square&logo=go&logoColor=white"></a>
  <a href="#-docker"><img alt="Docker image" src="https://img.shields.io/badge/docker-ghcr.io-2496ed?style=flat-square&logo=docker&logoColor=white"></a>
</p>

<p align="center">
  <a href="https://github.com/NeoLabs-Systems/umbrel-app-store"><img src="https://img.shields.io/badge/Install%20on-umbrelOS-5351fb?style=for-the-badge&amp;logo=umbrel&amp;logoColor=white" alt="Install on umbrelOS"></a>
  <a href="https://discord.gg/f59rg2RwUT"><img src="https://img.shields.io/badge/Join%20NeoLabs-Discord-5865F2?style=for-the-badge&amp;logo=discord&amp;logoColor=white" alt="Join the NeoLabs Discord"></a>
</p>

<table>
  <tr>
    <td width="33%" valign="top">
      <h3>🖥️ Multi-protocol</h3>
      SSH (<code>@xterm/xterm</code>), VNC, Apple Remote Desktop, Proxmox VE and JetKVM in one tabbed console.
    </td>
    <td width="33%" valign="top">
      <h3>🔐 Encrypted</h3>
      Passwords, SSH private keys, API tokens and 2FA secrets encrypted at rest with AES-256-GCM (<code>secretbox</code>).
    </td>
    <td width="33%" valign="top">
      <h3>🪶 Lightweight</h3>
      One Go binary, one SQLite file, zero external CDNs. Built on <code>neolabs-go</code> and <code>neolabs-flutter</code>.
    </td>
  </tr>
</table>

---

## 🚀 Install

| | | |
| --- | --- | --- |
| 🐳 **Docker** | Home servers, NAS boxes and VPS. | [Docker Compose](#-docker) |
| 🛠️ **From source** | Go 1.27 + Flutter Web bundle. | [Development](#%EF%B8%8F-development) |

Then open **http://localhost:8090/app/** (or your server's address). The first account you create becomes the administrator.

## ✨ What it does

<table>
  <tr>
    <td width="33%" valign="top"><b>💻 Real SSH terminals</b><br>Multi-tab interactive PTY sessions rendered by locally bundled <code>@xterm/xterm</code> with resize, links and focus mode.</td>
    <td width="33%" valign="top"><b>🖼️ VNC &amp; Apple Remote Desktop</b><br>Built-in RFB 3.8 &amp; ARD (DH-Auth) WebSocket proxy with a zero-CDN HTML5 Canvas viewer.</td>
    <td width="33%" valign="top"><b>🧱 Proxmox VE</b><br>Live cluster nodes, QEMU VMs and LXC containers with CPU/RAM stats and one-click start, reboot and stop.</td>
  </tr>
  <tr>
    <td valign="top"><b>⚡ Quick-exec snippets</b><br>Save reusable shell commands and run them directly against any SSH host or send them to the active terminal.</td>
    <td valign="top"><b>🗂️ Structured inventory</b><br>Organize hosts into Remote (SSH, VNC, ARD) and Platform (Proxmox, JetKVM) categories with groups, tags and TCP reachability tests.</td>
    <td valign="top"><b>⌨️ Command palette</b><br>Press <code>Cmd/Ctrl+K</code> anywhere to jump straight into a server session or fire a snippet.</td>
  </tr>
  <tr>
    <td valign="top"><b>📱 QR-code sign-in &amp; 2FA</b><br>Approve browser sessions from a signed-in device via <code>neolabs-go/qrlogin</code> and protect accounts with TOTP 2FA.</td>
    <td valign="top"><b>👥 Multi-user &amp; Admin</b><br>Isolated host inventories per account, registration controls, user management and audit logging.</td>
    <td valign="top"><b>🌍 English &amp; German</b><br>Automatic browser language detection plus a manual switcher under <i>Settings → General</i>.</td>
  </tr>
</table>

## 🐳 Docker

```bash
git clone --branch main https://github.com/NeoLabs-Systems/NeoAccess.git && cd NeoAccess
docker compose up -d --build
```

All state (SQLite database, encrypted credentials, sessions) lives in the `/data` volume. See [`.env.example`](.env.example) for configuration variables (`NEOACCESS_ADDR`, `NEOACCESS_DATA_DIR`, `NEOACCESS_SESSION_SECRET`, `NEOACCESS_VAULT_KEY`, `NEOACCESS_ALLOW_REGISTRATION`).

## 🛠️ Development

```bash
# Run Go backend tests (with race detector & live in-process SSH/VNC/Proxmox/QR E2E)
go vet ./...
go test -race ./...

# Start the Go server (serves API, WebSockets, embedded viewers & /app/ SPA)
go run ./cmd/neoaccess

# Analyze, test and build the Flutter Web client
cd flutter_app
flutter analyze --no-pub
flutter test --no-pub
flutter build web --release --no-tree-shake-icons --base-href /app/
```

## 🧪 Project status

- **Beta.** Maintained actively. Expect breaking changes before 1.0.
- **Help.** [Issues](https://github.com/NeoLabs-Systems/NeoAccess/issues) for bugs and feature requests.

## 📄 License

AGPL-3.0-only.

<p align="center"><sub>Made with ❤️ by <a href="https://github.com/neooriginal">Neo</a> · <a href="https://github.com/NeoLabs-Systems">NeoLabs Systems</a></sub></p>
