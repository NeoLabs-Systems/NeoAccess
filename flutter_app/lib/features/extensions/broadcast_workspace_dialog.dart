import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';

/// Opens the modular Multi-Server Broadcast Command Runner dialog.
Future<void> showBroadcastWorkspaceDialog(
  BuildContext context, {
  required NeoAccessController controller,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _BroadcastWorkspaceDialog(controller: controller),
  );
}

class _BroadcastHostResult {
  const _BroadcastHostResult({
    required this.hostId,
    required this.hostName,
    required this.ok,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.durationMs,
  });

  final String hostId;
  final String hostName;
  final bool ok;
  final int exitCode;
  final String stdout;
  final String stderr;
  final int durationMs;

  factory _BroadcastHostResult.fromJson(Map<String, dynamic> j) =>
      _BroadcastHostResult(
        hostId: (j['hostId'] as String?) ?? '',
        hostName: (j['hostName'] as String?) ?? '',
        ok: j['ok'] == true,
        exitCode: (j['exitCode'] as num?)?.toInt() ?? -1,
        stdout: (j['stdout'] as String?) ?? '',
        stderr: (j['stderr'] as String?) ?? '',
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
      );
}

class _BroadcastWorkspaceDialog extends StatefulWidget {
  const _BroadcastWorkspaceDialog({required this.controller});

  final NeoAccessController controller;

  @override
  State<_BroadcastWorkspaceDialog> createState() =>
      _BroadcastWorkspaceDialogState();
}

class _BroadcastWorkspaceDialogState extends State<_BroadcastWorkspaceDialog> {
  final Set<String> _selectedIds = <String>{};
  final TextEditingController _cmdCtrl = TextEditingController();
  bool _running = false;
  String? _error;
  List<_BroadcastHostResult> _results = const [];

  @override
  void initState() {
    super.initState();
    for (final h in widget.controller.sshHosts) {
      _selectedIds.add(h.id);
    }
  }

  @override
  void dispose() {
    _cmdCtrl.dispose();
    super.dispose();
  }

  void _selectFolder(String groupId) {
    setState(() {
      for (final h in widget.controller.sshHosts) {
        if (h.groupId == groupId) _selectedIds.add(h.id);
      }
    });
  }

  Future<void> _run() async {
    final cmd = _cmdCtrl.text.trim();
    if (cmd.isEmpty || _selectedIds.isEmpty) return;
    setState(() {
      _running = true;
      _error = null;
      _results = const [];
    });
    try {
      final data = await widget.controller.api.broadcastRun(
        hostIds: _selectedIds.toList(),
        command: cmd,
      );
      if (!mounted) return;
      final list = ((data['results'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(_BroadcastHostResult.fromJson)
          .toList();
      setState(() => _results = list);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is NeoApiException ? e.message : '$e');
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final hosts = widget.controller.sshHosts;
    final groups = widget.controller.groups;
    final snippets = widget.controller.snippets;
    final okCount = _results.where((r) => r.ok).length;
    final failCount = _results.length - okCount;

    return Dialog(
      backgroundColor: p.bgSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NeoRadius.card),
        side: BorderSide(color: p.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1020, maxHeight: 700),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: <Widget>[
                  Icon(Icons.campaign_outlined, color: p.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Broadcast Runner',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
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
                        'Add SSH or Proxmox servers to broadcast commands.',
                  ),
                ),
              )
            else
              Expanded(
                child: Row(
                  children: <Widget>[
                    // Left: target host selector
                    SizedBox(
                      width: 290,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                            child: Row(
                              children: <Widget>[
                                Text(
                                  'Targets (${_selectedIds.length}/${hosts.length})',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.textSecondary,
                                  ),
                                ),
                                const Spacer(),
                                TextButton(
                                  onPressed: () => setState(() {
                                    if (_selectedIds.length == hosts.length) {
                                      _selectedIds.clear();
                                    } else {
                                      _selectedIds.addAll(hosts.map((h) => h.id));
                                    }
                                  }),
                                  child: Text(
                                    _selectedIds.length == hosts.length
                                        ? 'Clear'
                                        : 'All',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (groups.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: <Widget>[
                                  for (final g in groups)
                                    ActionChip(
                                      avatar: const Icon(
                                        Icons.folder_outlined,
                                        size: 14,
                                      ),
                                      label: Text(g.name),
                                      onPressed: () => _selectFolder(g.id),
                                    ),
                                ],
                              ),
                            ),
                          Divider(height: 1, color: p.border),
                          Expanded(
                            child: ListView.builder(
                              itemCount: hosts.length,
                              itemBuilder: (context, index) {
                                final h = hosts[index];
                                final checked = _selectedIds.contains(h.id);
                                return CheckboxListTile(
                                  dense: true,
                                  value: checked,
                                  title: Text(
                                    h.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    h.hostname,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: kNeoFontMono,
                                      package: kNeoFontPackage,
                                      fontSize: 11,
                                      color: p.textMuted,
                                    ),
                                  ),
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      _selectedIds.add(h.id);
                                    } else {
                                      _selectedIds.remove(h.id);
                                    }
                                  }),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    VerticalDivider(width: 1, color: p.border),
                    // Right: command input + live parallel results
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: TextField(
                                    controller: _cmdCtrl,
                                    style: TextStyle(
                                      fontFamily: kNeoFontMono,
                                      package: kNeoFontPackage,
                                      fontSize: 13,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Command to broadcast',
                                      hintText: 'uptime && uname -sr',
                                      isDense: true,
                                    ),
                                    onSubmitted: (_) => _running ? null : _run(),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                FilledButton.icon(
                                  onPressed:
                                      _running || _selectedIds.isEmpty ? null : _run,
                                  icon: _running
                                      ? const SizedBox.square(
                                          dimension: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.play_arrow_rounded, size: 18),
                                  label: const Text('Run'),
                                ),
                              ],
                            ),
                            if (snippets.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 32,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: snippets.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 6),
                                  itemBuilder: (context, idx) {
                                    final s = snippets[idx];
                                    return ActionChip(
                                      label: Text(s.name),
                                      onPressed: () => _cmdCtrl.text = s.command,
                                    );
                                  },
                                ),
                              ),
                            ],
                            if (_error != null) ...<Widget>[
                              const SizedBox(height: 10),
                              Text(_error!, style: TextStyle(color: p.danger)),
                            ],
                            if (_results.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 12),
                              Text(
                                '$okCount succeeded · $failCount failed',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: failCount > 0 ? p.warning : p.success,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Expanded(
                              child: _results.isEmpty
                                  ? Center(
                                      child: Text(
                                        _running
                                            ? 'Running across ${_selectedIds.length} servers…'
                                            : 'Select targets and run a command to see per-host output.',
                                        style: TextStyle(color: p.textMuted),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: _results.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, idx) {
                                        final r = _results[idx];
                                        final output = [
                                          if (r.stdout.trim().isNotEmpty)
                                            r.stdout.trimRight(),
                                          if (r.stderr.trim().isNotEmpty)
                                            r.stderr.trimRight(),
                                        ].join('\n');
                                        return Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: p.bgTertiary,
                                            borderRadius: BorderRadius.circular(
                                              NeoRadius.control,
                                            ),
                                            border: Border.all(
                                              color: r.ok
                                                  ? p.border
                                                  : p.danger.withValues(alpha: 0.45),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Row(
                                                children: <Widget>[
                                                  Icon(
                                                    r.ok
                                                        ? Icons.check_circle_outline_rounded
                                                        : Icons.error_outline_rounded,
                                                    size: 16,
                                                    color: r.ok
                                                        ? p.success
                                                        : p.danger,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      r.hostName,
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.w600,
                                                        color: p.textPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                  Text(
                                                    'exit ${r.exitCode} · ${r.durationMs} ms',
                                                    style: TextStyle(
                                                      fontFamily: kNeoFontMono,
                                                      package: kNeoFontPackage,
                                                      fontSize: 11.5,
                                                      color: p.textMuted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (output.isNotEmpty) ...<Widget>[
                                                const SizedBox(height: 8),
                                                SelectableText(
                                                  output,
                                                  style: TextStyle(
                                                    fontFamily: kNeoFontMono,
                                                    package: kNeoFontPackage,
                                                    fontSize: 12,
                                                    color: p.textSecondary,
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
