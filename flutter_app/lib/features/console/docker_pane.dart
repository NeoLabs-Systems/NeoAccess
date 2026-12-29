import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';

class _DockerContainer {
  const _DockerContainer({
    required this.id,
    required this.names,
    required this.image,
    required this.state,
    required this.status,
    required this.ports,
  });

  final String id;
  final String names;
  final String image;
  final String state;
  final String status;
  final String ports;

  bool get isRunning => state == 'running';

  factory _DockerContainer.fromJson(Map<String, dynamic> j) => _DockerContainer(
    id: (j['id'] as String?) ?? '',
    names: (j['names'] as String?) ?? '',
    image: (j['image'] as String?) ?? '',
    state: ((j['state'] as String?) ?? '').toLowerCase(),
    status: (j['status'] as String?) ?? '',
    ports: (j['ports'] as String?) ?? '',
  );
}

class _ComposeStack {
  const _ComposeStack({
    required this.name,
    required this.status,
    required this.configFiles,
  });

  final String name;
  final String status;
  final String configFiles;

  factory _ComposeStack.fromJson(Map<String, dynamic> j) => _ComposeStack(
    name: (j['name'] as String?) ?? '',
    status: (j['status'] as String?) ?? '',
    configFiles: (j['configFiles'] as String?) ?? '',
  );
}

/// Native Console tab pane for Docker & Compose management, styled to match
/// [ProxmoxPane] with [NeoSettingsGroup] and [NeoSettingsRow] sections.
class DockerPane extends StatefulWidget {
  const DockerPane({
    super.key,
    required this.controller,
    required this.host,
  });

  final NeoAccessController controller;
  final HostItem host;

  @override
  State<DockerPane> createState() => _DockerPaneState();
}

class _DockerPaneState extends State<DockerPane> {
  bool _loading = true;
  String? _error;
  final Set<String> _busyIds = <String>{};
  List<_DockerContainer> _containers = const [];
  List<_ComposeStack> _projects = const [];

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
      final data = await widget.controller.api.dockerOverview(widget.host.id);
      if (!mounted) return;
      if (data['available'] == false) {
        setState(() {
          _containers = const [];
          _projects = const [];
          _error = (data['error'] as String?) ?? 'Docker unavailable on host.';
        });
        return;
      }
      setState(() {
        _containers = ((data['containers'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_DockerContainer.fromJson)
            .toList();
        _projects = ((data['projects'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_ComposeStack.fromJson)
            .toList();
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is NeoApiException ? e.message : '$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runAction(_DockerContainer c, String action) async {
    setState(() => _busyIds.add(c.id));
    try {
      await widget.controller.api.dockerAction(widget.host.id, c.id, action);
      if (mounted) {
        showNeoToast(context, '${c.names}: $action');
        await _load();
      }
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(c.id));
    }
  }

  Future<void> _showLogs(_DockerContainer c) async {
    String logs = '';
    String? err;
    try {
      logs = await widget.controller.api.dockerLogs(widget.host.id, c.id);
    } catch (e) {
      err = e is NeoApiException ? e.message : '$e';
    }
    if (!mounted) return;
    final p = paletteOf(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Logs · ${c.names}'),
        content: SizedBox(
          width: 760,
          height: 460,
          child: err != null
              ? Text(err, style: TextStyle(color: p.danger))
              : Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.bgTertiary,
                    borderRadius: BorderRadius.circular(NeoRadius.control),
                    border: Border.all(color: p.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      logs.isEmpty ? '(no log output)' : logs,
                      style: TextStyle(
                        fontFamily: kNeoFontMono,
                        package: kNeoFontPackage,
                        fontSize: 12,
                        color: p.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _openShell(_DockerContainer c) {
    widget.controller.openHostSession(
      widget.host,
      protocolOverride: HostProtocol.ssh,
      initialCommand: 'docker exec -it ${c.names} sh',
      customTitle: '${c.names} (${widget.host.name})',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final host = widget.host;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        Row(
          children: <Widget>[
            ProtocolBadge(protocol: HostProtocol.docker),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    host.name,
                    style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                  ),
                  Text(
                    '${host.hostname}:${host.port}',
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
              onPressed: () => widget.controller.openHostSession(
                host,
                protocolOverride: HostProtocol.ssh,
              ),
              icon: const Icon(Icons.terminal_rounded, size: 16),
              label: Text(t.proxmoxOpenSsh),
            ),
            const SizedBox(width: 8),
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
            icon: Icons.inventory_2_outlined,
            title: 'Docker unavailable',
            description: _error!,
            action: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(t.commonRefresh),
                ),
                OutlinedButton.icon(
                  onPressed: () => widget.controller.openHostSession(
                    host,
                    protocolOverride: HostProtocol.ssh,
                  ),
                  icon: const Icon(Icons.terminal_rounded, size: 16),
                  label: Text(t.proxmoxOpenSsh),
                ),
              ],
            ),
          )
        else ...<Widget>[
          if (_projects.isNotEmpty)
            NeoSettingsGroup(
              palette: p,
              title: 'Compose Stacks (${_projects.length})',
              children: <Widget>[
                for (final s in _projects)
                  NeoSettingsRow(
                    palette: p,
                    label: s.name,
                    tag: s.status.toUpperCase(),
                    description: s.configFiles.isEmpty
                        ? 'Docker Compose project'
                        : s.configFiles,
                  ),
              ],
            ),
          NeoSettingsGroup(
            palette: p,
            title: 'Containers (${_containers.length})',
            children: <Widget>[
              if (_containers.isEmpty)
                NeoSettingsRow(
                  palette: p,
                  label: 'No containers found on this host.',
                )
              else
                for (final c in _containers)
                  NeoSettingsRow(
                    palette: p,
                    label: c.names,
                    tag: c.state.toUpperCase(),
                    description: c.ports.isEmpty
                        ? '${c.image} · ${c.status}'
                        : '${c.image} · ${c.status} · ${c.ports}',
                    control: _busyIds.contains(c.id)
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              if (!c.isRunning)
                                FilledButton.icon(
                                  onPressed: () => _runAction(c, 'start'),
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 16,
                                  ),
                                  label: Text(t.consoleProxmoxStart),
                                )
                              else ...<Widget>[
                                FilledButton.tonalIcon(
                                  onPressed: () => _openShell(c),
                                  icon: const Icon(
                                    Icons.terminal_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Shell'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _runAction(c, 'restart'),
                                  icon: const Icon(
                                    Icons.restart_alt_rounded,
                                    size: 16,
                                  ),
                                  label: Text(t.consoleProxmoxReboot),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _runAction(c, 'stop'),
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
                              OutlinedButton.icon(
                                onPressed: () => _showLogs(c),
                                icon: const Icon(
                                  Icons.article_outlined,
                                  size: 16,
                                ),
                                label: const Text('Logs'),
                              ),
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
