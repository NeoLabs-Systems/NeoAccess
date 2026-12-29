import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';

class ProxmoxPane extends StatefulWidget {
  const ProxmoxPane({
    super.key,
    required this.controller,
    required this.host,
  });

  final NeoAccessController controller;
  final HostItem host;

  @override
  State<ProxmoxPane> createState() => _ProxmoxPaneState();
}

class _ProxmoxPaneState extends State<ProxmoxPane> {
  bool _loading = true;
  String? _error;
  List<ProxmoxResource> _resources = const [];
  final Set<String> _busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.controller.api.listProxmoxResources(
        widget.host.id,
      );
      if (mounted) setState(() => _resources = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _powerAction(ProxmoxResource res, String action) async {
    final t = AppL10n.of(context);
    setState(() => _busyIds.add(res.id));
    try {
      await widget.controller.api.proxmoxAction(
        hostId: widget.host.id,
        node: res.node,
        kind: res.type,
        vmid: res.vmid,
        action: action,
      );
      await _load();
      if (mounted) {
        showNeoToast(context, t.consoleProxmoxActionSent(action, res.name));
      }
    } catch (e) {
      if (mounted) showNeoToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(res.id));
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    final gb = bytes / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(1)} GB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(0)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final nodes = _resources.where((r) => r.type == 'node').toList();
    final guests = _resources.where((r) => r.type != 'node').toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        Row(
          children: <Widget>[
            ProtocolBadge(protocol: HostProtocol.proxmox),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    widget.host.name,
                    style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                  ),
                  Text(
                    '${widget.host.hostname}:${widget.host.port}',
                    style: TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 12,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(t.commonRefresh),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          NeoAccessEmptyState(
            icon: Icons.cloud_off_rounded,
            title: t.commonServerUnreachable,
            description: _error!,
            action: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(t.commonRefresh),
            ),
          )
        else ...<Widget>[
          if (nodes.isNotEmpty) ...<Widget>[
            NeoSettingsGroup(
              palette: p,
              title: t.consoleProxmoxResources,
              children: <Widget>[
                for (final n in nodes)
                  NeoSettingsRow(
                    palette: p,
                    label: n.name,
                    tag: n.status.toUpperCase(),
                    description:
                        'CPU ${(n.cpu * 100).toStringAsFixed(1)}% (${n.maxCpu} vCPU) · RAM ${_formatBytes(n.mem)} / ${_formatBytes(n.maxMem)}',
                  ),
              ],
            ),
          ],
          NeoSettingsGroup(
            palette: p,
            title: 'VMs & LXC (${guests.length})',
            children: <Widget>[
              if (guests.isEmpty)
                NeoSettingsRow(
                  palette: p,
                  label: t.consoleProxmoxEmpty,
                )
              else
                for (final g in guests)
                  NeoSettingsRow(
                    palette: p,
                    label: '${g.name} (${g.vmid})',
                    tag: '${g.type.toUpperCase()} · ${g.status.toUpperCase()}',
                    description:
                        'Node: ${g.node} · CPU ${(g.cpu * 100).toStringAsFixed(1)}% · RAM ${_formatBytes(g.mem)} / ${_formatBytes(g.maxMem)}',
                    control: _busyIds.contains(g.id)
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (!g.isRunning)
                                FilledButton.icon(
                                  onPressed: () => _powerAction(g, 'start'),
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 16,
                                  ),
                                  label: Text(t.consoleProxmoxStart),
                                )
                              else ...<Widget>[
                                OutlinedButton.icon(
                                  onPressed: () => _powerAction(g, 'reboot'),
                                  icon: const Icon(
                                    Icons.restart_alt_rounded,
                                    size: 16,
                                  ),
                                  label: Text(t.consoleProxmoxReboot),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () => _powerAction(g, 'stop'),
                                  icon: Icon(
                                    Icons.stop_rounded,
                                    size: 16,
                                    color: p.danger,
                                  ),
                                  label: Text(
                                    t.consoleProxmoxStop,
                                    style: TextStyle(color: p.danger),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
            ],
          ),
        ],
      ],
    );
  }
}
