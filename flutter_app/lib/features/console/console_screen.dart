import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';
import 'package:xterm2/xterm.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../proxmox/proxmox_pane.dart';
import 'vnc_viewer_pane.dart';

class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen> {
  bool _showSnippetsDrawer = false;

  TerminalTheme _buildTerminalTheme(NeoLabsPalette p, Brightness brightness) {
    return TerminalTheme(
      cursor: p.accent,
      selection: p.accent.withValues(alpha: 0.30),
      foreground: p.textPrimary,
      background: brightness == Brightness.dark
          ? const Color(0xFF0A0F0C)
          : const Color(0xFF141A16),
      black: const Color(0xFF1C2420),
      red: p.danger,
      green: p.success,
      yellow: p.accent,
      blue: p.info,
      magenta: const Color(0xFFC594C5),
      cyan: p.info,
      white: const Color(0xFFECEFE5),
      brightBlack: const Color(0xFF6B7567),
      brightRed: p.danger,
      brightGreen: p.accentAlt,
      brightYellow: p.accentHover,
      brightBlue: p.info,
      brightMagenta: const Color(0xFFD8A6D8),
      brightCyan: p.info,
      brightWhite: const Color(0xFFFFFFFF),
      searchHitBackground: p.accentMuted,
      searchHitBackgroundCurrent: p.accent,
      searchHitForeground: p.onAccent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final sessions = widget.controller.sessions;
    final active = widget.controller.activeSession;

    if (sessions.isEmpty || active == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: NeoAccessEmptyState(
              icon: Icons.terminal_rounded,
              title: 'Keine aktive Konsole',
              description:
                  'Öffne eine Verbindung über den Server-Tab oder drücke Strg/Cmd + K für den Schnellzugriff.',
              action: FilledButton.icon(
                onPressed: () => widget.controller.setTab(AppTab.servers),
                icon: const Icon(Icons.dns_outlined, size: 17),
                label: const Text('Zu den Servern'),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Horizontal session tab bar
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: p.bgSecondary,
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final s = sessions[index];
                    final isSelected = s.id == active.id;
                    return ListenableBuilder(
                      listenable: s,
                      builder: (context, _) => _SessionTabPill(
                        session: s,
                        selected: isSelected,
                        onTap: () => widget.controller.selectSession(s.id),
                        onClose: () => widget.controller.closeSession(s.id),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Neuen Server öffnen',
                onPressed: () => widget.controller.setTab(AppTab.servers),
                icon: const Icon(Icons.add_rounded, size: 19),
              ),
              IconButton(
                tooltip: 'Snippets-Leiste',
                onPressed: () => setState(
                  () => _showSnippetsDrawer = !_showSnippetsDrawer,
                ),
                icon: Icon(
                  Icons.code_rounded,
                  size: 19,
                  color: _showSnippetsDrawer ? p.accent : p.textSecondary,
                ),
              ),
              IconButton(
                tooltip: widget.controller.focusMode
                    ? 'Sidebar einblenden'
                    : 'Fokus-Modus (Sidebar ausblenden)',
                onPressed: widget.controller.toggleFocusMode,
                icon: Icon(
                  widget.controller.focusMode
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  size: 19,
                ),
              ),
            ],
          ),
        ),
        // Active session status bar + body + optional snippets drawer
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: ListenableBuilder(
                  listenable: active,
                  builder: (context, _) {
                    if (active.host.protocol == HostProtocol.vnc ||
                        active.host.protocol == HostProtocol.ard) {
                      return VncViewerPane(
                        key: ValueKey<String>('vnc-${active.id}'),
                        viewerUrl: widget.controller.api.vncViewerUrl(
                          active.host.id,
                        ),
                      );
                    }
                    if (active.host.protocol == HostProtocol.proxmox) {
                      return ProxmoxPane(
                        key: ValueKey<String>('pve-${active.id}'),
                        controller: widget.controller,
                        host: active.host,
                      );
                    }
                    if (active.host.protocol != HostProtocol.ssh) {
                      return _ProtocolPreviewPane(session: active);
                    }
                    final brightness = Theme.of(context).brightness;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _TerminalStatusBar(session: active),
                        Expanded(
                          child: Container(
                            color: brightness == Brightness.dark
                                ? const Color(0xFF0A0F0C)
                                : const Color(0xFF141A16),
                            padding: const EdgeInsets.all(6),
                            child: TerminalView(
                              active.terminal,
                              key: ValueKey<String>(active.id),
                              autofocus: true,
                              theme: _buildTerminalTheme(p, brightness),
                              textStyle: const TerminalStyle(
                                fontFamily: kNeoFontMono,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ),
                        _QuickKeysBar(session: active),
                      ],
                    );
                  },
                ),
              ),
              if (_showSnippetsDrawer)
                _ConsoleSnippetsDrawer(
                  controller: widget.controller,
                  onClose: () => setState(() => _showSnippetsDrawer = false),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SessionTabPill extends StatelessWidget {
  const _SessionTabPill({
    required this.session,
    required this.selected,
    required this.onTap,
    required this.onClose,
  });

  final ConsoleTabSession session;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClose;

  Color _dotColor(NeoLabsPalette p) {
    switch (session.state) {
      case SessionConnectionState.connected:
        return p.success;
      case SessionConnectionState.connecting:
        return p.warning;
      case SessionConnectionState.disconnected:
        return p.textMuted;
      case SessionConnectionState.error:
        return p.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Center(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(NeoRadius.control),
        child: Container(
          height: 32,
          padding: const EdgeInsets.only(left: 10, right: 4),
          decoration: BoxDecoration(
            color: selected ? p.accentMuted : p.bgTertiary,
            borderRadius: BorderRadius.circular(NeoRadius.control),
            border: Border.all(
              color: selected ? p.accent.withValues(alpha: 0.45) : p.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _dotColor(p),
                ),
              ),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  session.host.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kNeoFontSans,
                    package: kNeoFontPackage,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? p.textPrimary : p.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: onClose,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 14, color: p.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TerminalStatusBar extends StatelessWidget {
  const _TerminalStatusBar({required this.session});

  final ConsoleTabSession session;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final isError = session.state == SessionConnectionState.error;
    final isDisconnected = session.state == SessionConnectionState.disconnected;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: p.bgTertiary,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: <Widget>[
          ProtocolBadge(protocol: session.host.protocol, compact: true),
          const SizedBox(width: 10),
          Text(
            session.host.addressDisplay,
            style: TextStyle(
              fontFamily: kNeoFontMono,
              package: kNeoFontPackage,
              fontSize: 12,
              color: p.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              session.statusMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: isError
                    ? p.danger
                    : (isDisconnected ? p.warning : p.textMuted),
              ),
            ),
          ),
          if (isError || isDisconnected)
            TextButton.icon(
              onPressed: session.connect,
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Neu verbinden'),
            ),
        ],
      ),
    );
  }
}

class _QuickKeysBar extends StatelessWidget {
  const _QuickKeysBar({required this.session});

  final ConsoleTabSession session;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final keys = <(String, String)>[
      ('ESC', '\x1b'),
      ('TAB', '\t'),
      ('CTRL+C', '\x03'),
      ('CTRL+D', '\x04'),
      ('CTRL+L', '\x0c'),
      ('↑', '\x1b[A'),
      ('↓', '\x1b[B'),
    ];
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: p.bgSecondary,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: keys.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final (label, seq) = keys[i];
          return Center(
            child: InkWell(
              onTap: () => session.sendText(seq),
              borderRadius: BorderRadius.circular(NeoRadius.tag),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: p.bgTertiary,
                  borderRadius: BorderRadius.circular(NeoRadius.tag),
                  border: Border.all(color: p.border),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ConsoleSnippetsDrawer extends StatelessWidget {
  const _ConsoleSnippetsDrawer({
    required this.controller,
    required this.onClose,
  });

  final NeoAccessController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final snippets = controller.snippets;
    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: p.bgSecondary,
        border: Border(left: BorderSide(color: p.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text('Snippets', style: neoSectionTitleStyle(p)),
                ),
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded, size: 17),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: p.border),
          Expanded(
            child: snippets.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Noch keine Snippets gespeichert.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.textMuted, fontSize: 13),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(10),
                    itemCount: snippets.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final sn = snippets[i];
                      return InkWell(
                        onTap: () => controller.runSnippetInActiveConsole(sn),
                        borderRadius: BorderRadius.circular(NeoRadius.control),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: p.bgCard,
                            borderRadius: BorderRadius.circular(NeoRadius.control),
                            border: Border.all(color: p.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                sn.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: p.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                sn.command,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: kNeoFontMono,
                                  package: kNeoFontPackage,
                                  fontSize: 11.5,
                                  color: p.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ProtocolPreviewPane extends StatelessWidget {
  const _ProtocolPreviewPane({required this.session});

  final ConsoleTabSession session;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final phaseHint = switch (session.host.protocol) {
      HostProtocol.vnc || HostProtocol.ard =>
        'Phase 2: Go-RFB/ARD-Proxy + eingebetteter noVNC-Viewer.',
      HostProtocol.proxmox =>
        'Phase 3: Proxmox VE Cluster-Sync, Power-Controls & direkte VM/LXC-Konsole.',
      HostProtocol.jetkvm =>
        'Phase 4: JetKVM WebRTC-Signaling-Proxy + BIOS/ATX-Steuerung.',
      HostProtocol.ssh => '',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: p.bgCard,
              borderRadius: BorderRadius.circular(NeoRadius.panel),
              border: Border.all(color: p.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ProtocolBadge(protocol: session.host.protocol),
                const SizedBox(height: 14),
                Text(
                  session.host.name,
                  style: neoSectionTitleStyle(p).copyWith(fontSize: 19),
                ),
                const SizedBox(height: 4),
                Text(
                  session.host.addressDisplay,
                  style: TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 13,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Dieser Host ist bereits sauber im Core & Vault angelegt. $phaseHint',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: p.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
