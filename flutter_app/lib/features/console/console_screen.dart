import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import '../extensions/broadcast_workspace_dialog.dart';
import '../proxmox/proxmox_pane.dart';
import 'docker_pane.dart';
import 'sftp_pane.dart';
import 'ssh_terminal_pane.dart';
import 'vnc_viewer_pane.dart';

class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen> {
  bool _showSnippetsDrawer = false;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final sessions = widget.controller.sessions;
    final active = widget.controller.activeSession;
    final broadcastEnabled =
        widget.controller.isExtensionEnabled('broadcast-runner');

    if (sessions.isEmpty || active == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: NeoAccessEmptyState(
              icon: Icons.terminal_rounded,
              title: t.consoleEmptyTitle,
              description: t.consoleEmptyDescription,
              action: Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () => widget.controller.setTab(AppTab.servers),
                    icon: const Icon(Icons.dns_outlined, size: 17),
                    label: Text(t.navServers),
                  ),
                  if (broadcastEnabled)
                    OutlinedButton.icon(
                      onPressed: () => showBroadcastWorkspaceDialog(
                        context,
                        controller: widget.controller,
                      ),
                      icon: const Icon(Icons.campaign_outlined, size: 17),
                      label: const Text('Broadcast'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final activeIdx = sessions
        .indexWhere((s) => s.id == active.id)
        .clamp(0, sessions.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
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
                    return _SessionTabPill(
                      session: s,
                      selected: isSelected,
                      onTap: () => widget.controller.selectSession(s.id),
                      onClose: () => widget.controller.closeSession(s.id),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              if (widget.controller.isRecordingProtocol(
                active.effectiveProtocol,
              )) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(NeoRadius.pill),
                    border: Border.all(
                      color: p.danger.withValues(alpha: 0.35),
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
                          color: p.danger,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'REC',
                        style: TextStyle(
                          fontFamily: kNeoFontMono,
                          package: kNeoFontPackage,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: p.danger,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (broadcastEnabled) ...<Widget>[
                SizedBox(
                  height: 30,
                  child: OutlinedButton.icon(
                    onPressed: () => showBroadcastWorkspaceDialog(
                      context,
                      controller: widget.controller,
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.campaign_outlined, size: 15),
                    label: const Text(
                      'Broadcast',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              IconButton(
                tooltip: t.consoleQuickOpen,
                onPressed: () => widget.controller.setTab(AppTab.servers),
                icon: const Icon(Icons.add_rounded, size: 19),
              ),
              IconButton(
                tooltip: t.navSnippets,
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
                    ? t.consoleExitFocusMode
                    : t.consoleFocusMode,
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
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: IndexedStack(
                  index: activeIdx,
                  children: sessions
                      .map((s) => _buildSessionPane(s))
                      .toList(),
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

  Widget _buildSessionPane(ConsoleTabSession session) {
    switch (session.effectiveProtocol) {
      case HostProtocol.ssh:
        return SshTerminalPane(
          key: ValueKey<String>('ssh-${session.id}'),
          viewerUrl: widget.controller.api.sshViewerUrl(
            session.host.id,
            cmd: session.initialCommand,
          ),
          sessionKey: session.id,
        );
      case HostProtocol.sftp:
        return SftpPane(
          key: ValueKey<String>('sftp-${session.id}'),
          controller: widget.controller,
          host: session.host,
        );
      case HostProtocol.vnc:
      case HostProtocol.ard:
        return VncViewerPane(
          key: ValueKey<String>('vnc-${session.id}'),
          viewerUrl: widget.controller.api.vncViewerUrl(session.host.id),
        );
      case HostProtocol.proxmox:
        return ProxmoxPane(
          key: ValueKey<String>('pve-${session.id}'),
          controller: widget.controller,
          host: session.host,
        );
      case HostProtocol.docker:
        return DockerPane(
          key: ValueKey<String>('docker-${session.id}'),
          controller: widget.controller,
          host: session.host,
        );
      case HostProtocol.jetkvm:
        return _ProtocolPreviewPane(
          key: ValueKey<String>('kvm-${session.id}'),
          session: session,
        );
    }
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
                  color: p.success,
                ),
              ),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  session.tabLabel,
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
                borderRadius: BorderRadius.circular(NeoRadius.tag),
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
    final t = AppL10n.of(context);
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
                  child: Text(t.navSnippets, style: neoSectionTitleStyle(p)),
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
                        t.snippetsEmptyTitle,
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
                            borderRadius: BorderRadius.circular(
                              NeoRadius.control,
                            ),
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
  const _ProtocolPreviewPane({super.key, required this.session});

  final ConsoleTabSession session;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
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
                  t.consoleJetKvmHint,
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
