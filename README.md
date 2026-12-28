# NeoAccess

Self-hosted remote control workspace for SSH, VNC / Apple Remote Desktop, Proxmox VE, and IP-KVMs (JetKVM), built on `neolabs-go` and `neolabs-flutter`.

## Architecture

- **Go Server** (`cmd/neoaccess`, `internal/`): SQLite storage (`dbx`), AES-256-GCM credential vault (`secretbox`), signed sessions (`sessionx`), WebSocket gateway (`wsgate`), and modular protocol adapters (`internal/protocols/`).
- **Flutter Web App** (`flutter_app/`): NeoLabs Control Surface UI (`neolabs_flutter`) with feature-first modules (`hosts`, `console`, `vault`, `snippets`, `settings`).

## Development

```bash
# Run Go server (serves API + /ws/ssh/{hostId} + /app/ Flutter Web SPA)
go run ./cmd/neoaccess

# Build Flutter Web frontend
cd flutter_app && flutter build web --base-href /app/
```

## Roadmap

1. **Phase 1**: Core + Vault + Hosts + Multi-Tab SSH Console + Snippets + Command Palette (`Cmd/Ctrl+K`)
2. **Phase 2**: VNC & Apple Remote Desktop (ARD) proxy + viewer
3. **Phase 3**: Proxmox VE cluster sync, power controls & console
4. **Phase 4**: JetKVM / IP-KVM WebRTC integration
