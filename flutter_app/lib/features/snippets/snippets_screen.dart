import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';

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

  HostItem? _boundHostFor(SnippetItem snippet, List<HostItem> sshHosts) {
    final id = snippet.hostId;
    if (id == null || id.isEmpty) return null;
    for (final h in sshHosts) {
      if (h.id == id) return h;
    }
    return null;
  }

  Future<void> _openEditor([SnippetItem? existing]) async {
    final t = AppL10n.of(context);
    final sshHosts = widget.controller.sshHosts;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final cmdCtrl = TextEditingController(text: existing?.command ?? '');
    final tagsCtrl = TextEditingController(
      text: existing?.tags.join(', ') ?? '',
    );
    String? selectedHostId =
        existing?.hostId != null &&
            sshHosts.any((h) => h.id == existing!.hostId)
        ? existing!.hostId
        : null;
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
                      existing == null ? t.snippetsAdd : t.snippetsEdit,
                      style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: t.snippetsName,
                        hintText: 'Docker Container Status',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descCtrl,
                      decoration: InputDecoration(
                        labelText: t.snippetsDescription,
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
                      decoration: InputDecoration(
                        labelText: t.snippetsCommand,
                        hintText:
                            'docker ps --format "table {{.Names}}\\t{{.Status}}"',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      initialValue: selectedHostId,
                      decoration: InputDecoration(
                        labelText: t.snippetsDefaultServer,
                      ),
                      items: <DropdownMenuItem<String?>>[
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(t.snippetsAskWhenRunning),
                        ),
                        for (final h in sshHosts)
                          DropdownMenuItem<String?>(
                            value: h.id,
                            child: Text(
                              '${h.name} (${h.addressDisplay})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: saving
                          ? null
                          : (v) => setLocal(() => selectedHostId = v),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: tagsCtrl,
                      decoration: InputDecoration(
                        labelText: t.snippetsTags,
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
                          child: Text(t.commonCancel),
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
                                          t.hostEditorValidationRequired,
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
                                        'hostId': selectedHostId,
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
                          child: Text(t.commonSave),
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
      showNeoToast(context, t.commonSave);
    }
  }

  Future<void> _openQuickExec(
    SnippetItem snippet, {
    bool forceAsk = false,
  }) async {
    final t = AppL10n.of(context);
    final sshHosts = widget.controller.sshHosts;
    if (sshHosts.isEmpty) {
      showNeoToast(context, t.snippetsNoSshHosts, isError: true);
      return;
    }

    final boundHost = forceAsk ? null : _boundHostFor(snippet, sshHosts);

    await showDialog<void>(
      context: context,
      builder: (_) => _QuickExecDialog(
        controller: widget.controller,
        snippet: snippet,
        sshHosts: sshHosts,
        fixedHost: boundHost,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final sshHosts = widget.controller.sshHosts;
    final q = _searchCtrl.text.trim().toLowerCase();
    final items = widget.controller.snippets.where((s) {
      if (q.isEmpty) return true;
      final boundHost = _boundHostFor(s, sshHosts);
      return s.name.toLowerCase().contains(q) ||
          s.command.toLowerCase().contains(q) ||
          s.description.toLowerCase().contains(q) ||
          s.tags.any((tag) => tag.toLowerCase().contains(q)) ||
          (boundHost != null && boundHost.name.toLowerCase().contains(q));
    }).toList();

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kNeoContentMaxWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 40),
          children: <Widget>[
            NeoAccessPageHeader(
              eyebrow: t.appTitle,
              title: t.snippetsTitle,
              subtitle: t.snippetsSubtitle,
              actions: <Widget>[
                FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(t.snippetsAdd),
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
                hintText: t.commonSearch,
              ),
            ),
            const SizedBox(height: 20),
            if (items.isEmpty)
              NeoAccessEmptyState(
                icon: Icons.bolt_rounded,
                title: t.snippetsEmptyTitle,
                description: t.snippetsEmptyDescription,
                action: FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(t.snippetsAdd),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 860 ? 2 : 1;
                  const gap = 14.0;
                  const cardHeight = 188.0;
                  final itemWidth =
                      (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: items.map((sn) {
                      final boundHost = _boundHostFor(sn, sshHosts);
                      return SizedBox(
                        width: itemWidth,
                        height: cardHeight,
                        child: _SnippetCard(
                          snippet: sn,
                          boundHost: boundHost,
                          onQuickExec: () => _openQuickExec(sn),
                          onRunOnOther: boundHost == null
                              ? null
                              : () => _openQuickExec(sn, forceAsk: true),
                          onCopy: () {
                            Clipboard.setData(ClipboardData(text: sn.command));
                            showNeoToast(context, t.commonCopied);
                          },
                          onEdit: () => _openEditor(sn),
                          onDelete: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(t.commonDelete),
                                content: Text(
                                  t.hostsDeleteConfirmBody(sn.name),
                                ),
                                actions: <Widget>[
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: Text(t.commonCancel),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: Text(t.commonDelete),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              await widget.controller.deleteSnippet(sn.id);
                              if (context.mounted) {
                                showNeoToast(context, t.commonDelete);
                              }
                            }
                          },
                        ),
                      );
                    }).toList(),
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
    required this.boundHost,
    required this.onQuickExec,
    required this.onRunOnOther,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
  });

  final SnippetItem snippet;
  final HostItem? boundHost;
  final VoidCallback onQuickExec;
  final VoidCallback? onRunOnOther;
  final VoidCallback onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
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
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            snippet.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: neoSectionTitleStyle(p),
                          ),
                        ),
                        if (boundHost != null) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(
                                NeoRadius.pill,
                              ),
                              border: Border.all(
                                color: p.accent.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.dns_outlined,
                                  size: 11.5,
                                  color: p.accent,
                                ),
                                const SizedBox(width: 4),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 120,
                                  ),
                                  child: Text(
                                    boundHost!.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: p.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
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
                    if (v == 'other') onRunOnOther?.call();
                    if (v == 'copy') onCopy();
                    if (v == 'edit') onEdit();
                    if (v == 'delete') onDelete();
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    if (onRunOnOther != null)
                      PopupMenuItem(
                        value: 'other',
                        child: Text(t.snippetsRunOnAnotherServer),
                      ),
                    PopupMenuItem(value: 'copy', child: Text(t.commonCopy)),
                    PopupMenuItem(value: 'edit', child: Text(t.commonEdit)),
                    PopupMenuItem(value: 'delete', child: Text(t.commonDelete)),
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
                  label: Text(
                    boundHost != null
                        ? '${t.snippetsRun} · ${boundHost!.name}'
                        : t.snippetsRun,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: t.commonCopy,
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
    this.fixedHost,
  });

  final NeoAccessController controller;
  final SnippetItem snippet;
  final List<HostItem> sshHosts;

  /// When non-null, execution starts immediately on this host without asking
  /// the user to pick a server first.
  final HostItem? fixedHost;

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
    _selectedHostId = widget.fixedHost?.id ?? widget.sshHosts.first.id;
    if (widget.fixedHost != null) {
      unawaited(_execute());
    }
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
    final t = AppL10n.of(context);
    final fixed = widget.fixedHost;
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
                      '${t.snippetsRun}: ${widget.snippet.name}',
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
              if (fixed != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: p.bgSecondary,
                    borderRadius: BorderRadius.circular(NeoRadius.control),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.dns_outlined, size: 16, color: p.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${fixed.name} (${fixed.addressDisplay})',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: p.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _selectedHostId,
                  decoration: InputDecoration(labelText: t.snippetsSelectHost),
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
                        color: (_result!.ok ? p.success : p.danger).withValues(
                          alpha: 0.14,
                        ),
                        borderRadius: BorderRadius.circular(NeoRadius.tag),
                      ),
                      child: Text(
                        t.snippetsExitCode(_result!.exitCode),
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
                          t.snippetsNoOutput,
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
                    child: Text(t.commonClose),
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
                    label: Text(
                      _running
                          ? t.snippetsRunning
                          : (_result != null
                                ? t.snippetsRunAgain
                                : t.snippetsRun),
                    ),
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
