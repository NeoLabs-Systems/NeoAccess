import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

/// Opens the modular Docker & Compose Manager workspace dialog.
Future<void> showDockerWorkspaceDialog(
  BuildContext context, {
  required NeoAccessController controller,
  HostItem? initialHost,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _DockerWorkspaceDialog(
      controller: controller,
      initialHost: initialHost,
    ),
  );
}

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

class _DockerWorkspaceDialog extends StatefulWidget {
  const _DockerWorkspaceDialog({required this.controller, this.initialHost});

  final NeoAccessController controller;
  final HostItem? initialHost;

  @override
  State<_DockerWorkspaceDialog> createState() => _DockerWorkspaceDialogState();
}

class _DockerWorkspaceDialogState extends State<_DockerWorkspaceDialog> {
  HostItem? _selectedHost;
  int _tab = 0; // 0 = Containers, 1 = Compose Stacks
  bool _loading = false;
  String? _error;
  String? _busyContainerId;
  List<_DockerContainer> _containers = const [];
  List<_ComposeStack> _projects = const [];

  @override
  void initState() {
    super.initState();
    final eligible = widget.controller.sshHosts;
    if (widget.initialHost != null) {
      _selectedHost = widget.initialHost;
    } else if (eligible.isNotEmpty) {
      _selectedHost = eligible.first;
    }
    if (_selectedHost != null) {
      _load();
    }
  }

  Future<void> _load() async {
    final host = _selectedHost;
    if (host == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.controller.api.dockerOverview(host.id);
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
    final host = _selectedHost;
    if (host == null) return;
    setState(() => _busyContainerId = c.id);
    try {
      await widget.controller.api.dockerAction(host.id, c.id, action);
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
      if (mounted) setState(() => _busyContainerId = null);
    }
  }

  Future<void> _showLogs(_DockerContainer c) async {
    final host = _selectedHost;
    if (host == null) return;
    String logs = '';
    String? err;
    try {
      logs = await widget.controller.api.dockerLogs(host.id, c.id);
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
    final host = _selectedHost;
    if (host == null) return;
    Navigator.of(context).pop();
    widget.controller.openHostSession(
      host,
      protocolOverride: HostProtocol.ssh,
      initialCommand: 'docker exec -it ${c.names} sh',
      customTitle: '${c.names} (${host.name})',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final hosts = widget.controller.sshHosts;

    return Dialog(
      backgroundColor: p.bgSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NeoRadius.card),
        side: BorderSide(color: p.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: <Widget>[
                  Icon(Icons.inventory_2_outlined, color: p.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Docker & Compose Manager',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  if (hosts.isNotEmpty)
                    SizedBox(
                      width: 240,
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedHost?.id,
                        isDense: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        items: <DropdownMenuItem<String>>[
                          for (final h in hosts)
                            DropdownMenuItem<String>(
                              value: h.id,
                              child: Text(h.name, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (id) {
                          if (id == null) return;
                          setState(() {
                            _selectedHost = hosts.firstWhere((h) => h.id == id);
                          });
                          _load();
                        },
                      ),
                    ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.border),
            if (hosts.isEmpty)
              const Expanded(
                child: Center(
                  child: NeoAccessEmptyState(
                    icon: Icons.dns_outlined,
                    title: 'No SSH servers available',
                    description:
                        'Add an SSH or Proxmox host to manage Docker containers.',
                  ),
                ),
              )
            else ...<Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: <Widget>[
                    ChoiceChip(
                      label: Text('Containers (${_containers.length})'),
                      selected: _tab == 0,
                      onSelected: (_) => setState(() => _tab = 0),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Compose Stacks (${_projects.length})'),
                      selected: _tab == 1,
                      onSelected: (_) => setState(() => _tab = 1),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: p.border),
              Expanded(child: _buildBody(p)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody(NeoLabsPalette p) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, style: TextStyle(color: p.danger)),
        ),
      );
    }
    if (_tab == 1) {
      if (_projects.isEmpty) {
        return const Center(
          child: NeoAccessEmptyState(
            icon: Icons.layers_outlined,
            title: 'No Compose stacks found',
            description: 'No active Docker Compose projects reported on this host.',
          ),
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _projects.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final stack = _projects[index];
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.bgTertiary,
              borderRadius: BorderRadius.circular(NeoRadius.control),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.layers_outlined, color: p.accent, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        stack.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                      if (stack.configFiles.isNotEmpty)
                        Text(
                          stack.configFiles,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: kNeoFontMono,
                            package: kNeoFontPackage,
                            fontSize: 11.5,
                            color: p.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  stack.status,
                  style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                ),
              ],
            ),
          );
        },
      );
    }

    if (_containers.isEmpty) {
      return const Center(
        child: NeoAccessEmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'No containers found',
          description: 'Docker is reachable, but no containers exist on this host.',
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _containers.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final c = _containers[index];
        final busy = _busyContainerId == c.id;
        final stateColor = c.isRunning
            ? p.success
            : c.state == 'paused'
            ? p.warning
            : p.textMuted;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: p.bgTertiary,
            borderRadius: BorderRadius.circular(NeoRadius.control),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: stateColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            c.names,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          c.image,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: kNeoFontMono,
                            package: kNeoFontPackage,
                            fontSize: 11.5,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      c.ports.isEmpty ? c.status : '${c.status} · ${c.ports}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (busy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else ...<Widget>[
                if (c.isRunning) ...<Widget>[
                  IconButton(
                    tooltip: 'Shell (docker exec)',
                    onPressed: () => _openShell(c),
                    icon: const Icon(Icons.terminal_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Restart',
                    onPressed: () => _runAction(c, 'restart'),
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Stop',
                    onPressed: () => _runAction(c, 'stop'),
                    icon: Icon(Icons.stop_circle_outlined, size: 18, color: p.danger),
                  ),
                ] else
                  IconButton(
                    tooltip: 'Start',
                    onPressed: () => _runAction(c, 'start'),
                    icon: Icon(Icons.play_arrow_rounded, size: 20, color: p.success),
                  ),
                IconButton(
                  tooltip: 'Logs',
                  onPressed: () => _showLogs(c),
                  icon: const Icon(Icons.article_outlined, size: 18),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
