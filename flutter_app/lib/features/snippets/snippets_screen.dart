import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

class SnippetsScreen extends StatefulWidget {
  const SnippetsScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<SnippetsScreen> createState() => _SnippetsScreenState();
}

class _SnippetsScreenState extends State<SnippetsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor([SnippetItem? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final cmdCtrl = TextEditingController(text: existing?.command ?? '');
    final tagsCtrl = TextEditingController(
      text: existing?.tags.join(', ') ?? '',
    );
    String? error;
    var saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final p = paletteOf(ctx);
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      existing == null
                          ? 'Neues Snippet'
                          : 'Snippet bearbeiten',
                      style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        hintText: 'z.B. Docker Container Status',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Beschreibung (optional)',
                        hintText: 'Zeigt laufende Container tabellarisch an',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: cmdCtrl,
                      maxLines: 4,
                      style: const TextStyle(
                        fontFamily: kNeoFontMono,
                        package: kNeoFontPackage,
                        fontSize: 13,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Befehl / Skript',
                        hintText:
                            'docker ps --format "table {{.Names}}\\t{{.Status}}"',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tags (kommagetrennt)',
                        hintText: 'docker, linux, debug',
                      ),
                    ),
                    if (error != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        error!,
                        style: TextStyle(color: p.danger, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        TextButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.of(ctx).pop(false),
                          child: const Text('Abbrechen'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: saving
                              ? null
                              : () async {
                                  if (nameCtrl.text.trim().isEmpty ||
                                      cmdCtrl.text.trim().isEmpty) {
                                    setLocal(
                                      () => error =
                                          'Name und Befehl sind erforderlich.',
                                    );
                                    return;
                                  }
                                  setLocal(() {
                                    saving = true;
                                    error = null;
                                  });
                                  try {
                                    await widget.controller.saveSnippet(
                                      id: existing?.id,
                                      payload: <String, dynamic>{
                                        'name': nameCtrl.text.trim(),
                                        'description': descCtrl.text.trim(),
                                        'command': cmdCtrl.text,
                                        'tags': tagsCtrl.text
                                            .split(',')
                                            .map((e) => e.trim())
                                            .where((e) => e.isNotEmpty)
                                            .toList(),
                                      },
                                    );
                                    if (ctx.mounted) {
                                      Navigator.of(ctx).pop(true);
                                    }
                                  } catch (e) {
                                    setLocal(() {
                                      saving = false;
                                      error = e.toString();
                                    });
                                  }
                                },
                          child: const Text('Speichern'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
    cmdCtrl.dispose();
    tagsCtrl.dispose();
    if (saved == true && mounted) {
      showNeoToast(context, 'Snippet gespeichert.');
    }
  }

  Future<void> _openQuickExec(SnippetItem snippet) async {
    final sshHosts = widget.controller.sshHosts;
    if (sshHosts.isEmpty) {
      showNeoToast(
        context,
        'Kein SSH-Server vorhanden. Lege zuerst einen SSH-Host an.',
        isError: true,
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => _QuickExecDialog(
        controller: widget.controller,
        snippet: snippet,
        sshHosts: sshHosts,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final q = _searchCtrl.text.trim().toLowerCase();
    final items = widget.controller.snippets.where((s) {
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.command.toLowerCase().contains(q) ||
          s.description.toLowerCase().contains(q) ||
          s.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kNeoContentMaxWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 40),
          children: <Widget>[
            NeoAccessPageHeader(
              eyebrow: 'Quick-Actions',
              title: 'Snippets',
              subtitle:
                  'Führe gespeicherte Befehle direkt auf einem Ziel-Server aus – ganz ohne offene Shell.',
              actions: <Widget>[
                FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Snippet hinzufügen'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: p.textMuted,
                  size: 19,
                ),
                hintText: 'Snippets oder Befehle durchsuchen...',
              ),
            ),
            const SizedBox(height: 20),
            if (items.isEmpty)
              NeoAccessEmptyState(
                icon: Icons.bolt_rounded,
                title: 'Noch keine Snippets',
                description:
                    'Lege wiederkehrende Befehle wie System-Checks, Docker-Status oder Service-Restarts für 1-Klick-Ausführung ab.',
                action: FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Erstes Snippet erstellen'),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 860 ? 2 : 1;
                  const gap = 14.0;
                  const cardHeight = 176.0;
                  final itemWidth =
                      (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: items
                        .map(
                          (sn) => SizedBox(
                            width: itemWidth,
                            height: cardHeight,
                            child: _SnippetCard(
                              snippet: sn,
                              onQuickExec: () => _openQuickExec(sn),
                              onCopy: () {
                                Clipboard.setData(
                                  ClipboardData(text: sn.command),
                                );
                                showNeoToast(context, 'Befehl kopiert.');
                              },
                              onEdit: () => _openEditor(sn),
                              onDelete: () async {
                                await widget.controller.deleteSnippet(sn.id);
                                if (context.mounted) {
                                  showNeoToast(context, 'Snippet gelöscht.');
                                }
                              },
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _SnippetCard extends StatelessWidget {
  const _SnippetCard({
    required this.snippet,
    required this.onQuickExec,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
  });

  final SnippetItem snippet;
  final VoidCallback onQuickExec;
  final VoidCallback onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(NeoRadius.card),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      snippet.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: neoSectionTitleStyle(p),
                    ),
                    if (snippet.description.isNotEmpty)
                      Text(
                        snippet.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.textSecondary),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 28,
                height: 28,
                child: PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: p.textMuted,
                  ),
                  onSelected: (v) {
                    if (v == 'copy') onCopy();
                    if (v == 'edit') onEdit();
                    if (v == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const <PopupMenuEntry<String>>[
                    PopupMenuItem(value: 'copy', child: Text('Kopieren')),
                    PopupMenuItem(value: 'edit', child: Text('Bearbeiten')),
                    PopupMenuItem(value: 'delete', child: Text('Löschen')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: p.bgTertiary,
              borderRadius: BorderRadius.circular(NeoRadius.control),
              border: Border.all(color: p.border),
            ),
            child: Text(
              snippet.command,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kNeoFontMono,
                package: kNeoFontPackage,
                fontSize: 12,
                color: p.textSecondary,
              ),
            ),
          ),
          const Spacer(),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: onQuickExec,
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('Quick-Ausführen'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Befehl kopieren',
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded, size: 16),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickExecDialog extends StatefulWidget {
  const _QuickExecDialog({
    required this.controller,
    required this.snippet,
    required this.sshHosts,
  });

  final NeoAccessController controller;
  final SnippetItem snippet;
  final List<HostItem> sshHosts;

  @override
  State<_QuickExecDialog> createState() => _QuickExecDialogState();
}

class _QuickExecDialogState extends State<_QuickExecDialog> {
  late String _selectedHostId;
  bool _running = false;
  QuickExecResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedHostId = widget.sshHosts.first.id;
  }

  Future<void> _execute() async {
    setState(() {
      _running = true;
      _error = null;
      _result = null;
    });
    try {
      final res = await widget.controller.quickExecSnippet(
        _selectedHostId,
        widget.snippet.command,
      );
      if (mounted) setState(() => _result = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Quick-Ausführen: ${widget.snippet.name}',
                      style: neoSectionTitleStyle(p).copyWith(fontSize: 17),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.bgTertiary,
                  borderRadius: BorderRadius.circular(NeoRadius.control),
                  border: Border.all(color: p.border),
                ),
                child: SelectableText(
                  widget.snippet.command,
                  style: TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 12.5,
                    color: p.accent,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _selectedHostId,
                decoration: const InputDecoration(labelText: 'Ziel-Server (SSH)'),
                items: widget.sshHosts
                    .map(
                      (h) => DropdownMenuItem<String>(
                        value: h.id,
                        child: Text('${h.name} (${h.addressDisplay})'),
                      ),
                    )
                    .toList(),
                onChanged: _running
                    ? null
                    : (v) {
                        if (v != null) setState(() => _selectedHostId = v);
                      },
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: p.danger, fontSize: 13)),
              ],
              if (_result != null) ...<Widget>[
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (_result!.ok ? p.success : p.danger)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(NeoRadius.tag),
                      ),
                      child: Text(
                        'Exit ${_result!.exitCode}',
                        style: TextStyle(
                          fontFamily: kNeoFontMono,
                          package: kNeoFontPackage,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _result!.ok ? p.success : p.danger,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_result!.durationMs} ms',
                      style: TextStyle(
                        fontFamily: kNeoFontMono,
                        package: kNeoFontPackage,
                        fontSize: 11.5,
                        color: p.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 240),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.bgPrimary,
                    borderRadius: BorderRadius.circular(NeoRadius.control),
                    border: Border.all(color: p.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      [
                        if (_result!.stdout.trim().isNotEmpty)
                          _result!.stdout.trim(),
                        if (_result!.stderr.trim().isNotEmpty)
                          _result!.stderr.trim(),
                        if (_result!.stdout.trim().isEmpty &&
                            _result!.stderr.trim().isEmpty)
                          '(Keine Ausgabe)',
                      ].join('\n'),
                      style: TextStyle(
                        fontFamily: kNeoFontMono,
                        package: kNeoFontPackage,
                        fontSize: 12,
                        color: _result!.ok ? p.textPrimary : p.danger,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Schließen'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _running ? null : _execute,
                    icon: _running
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bolt_rounded, size: 17),
                    label: Text(_running ? 'Läuft...' : 'Ausführen'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
