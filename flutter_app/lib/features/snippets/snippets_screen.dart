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
                        hintText: 'docker ps --format "table {{.Names}}\\t{{.Status}}"',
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
                      Text(error!, style: TextStyle(color: p.danger, fontSize: 13)),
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
                                    if (ctx.mounted) Navigator.of(ctx).pop(true);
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

  void _runSnippet(SnippetItem snippet) {
    final ok = widget.controller.runSnippetInActiveConsole(snippet);
    if (!ok) {
      showNeoToast(
        context,
        'Keine aktive SSH-Konsole geöffnet – Befehl in die Zwischenablage kopiert.',
      );
      Clipboard.setData(ClipboardData(text: snippet.command));
    }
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
              eyebrow: 'Automatisierung',
              title: 'Snippets',
              subtitle:
                  'Speichere häufig genutzte Befehle und führe sie mit einem Klick in deiner offenen SSH-Konsole aus.',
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
                prefixIcon: Icon(Icons.search_rounded, color: p.textMuted, size: 19),
                hintText: 'Snippets oder Befehle durchsuchen...',
              ),
            ),
            const SizedBox(height: 20),
            if (items.isEmpty)
              NeoAccessEmptyState(
                icon: Icons.code_rounded,
                title: 'Noch keine Snippets',
                description:
                    'Lege wiederkehrende Befehle wie System-Updates, Docker-Logs oder Service-Restarts als Snippet ab.',
                action: FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Erstes Snippet erstellen'),
                ),
              )
            else
              Column(
                children: items
                    .map(
                      (sn) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          sn.name,
                                          style: neoSectionTitleStyle(p),
                                        ),
                                        if (sn.description.isNotEmpty) ...<Widget>[
                                          const SizedBox(height: 2),
                                          Text(
                                            sn.description,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  FilledButton.icon(
                                    onPressed: () => _runSnippet(sn),
                                    icon: const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Ausführen'),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    tooltip: 'Kopieren',
                                    onPressed: () {
                                      Clipboard.setData(
                                        ClipboardData(text: sn.command),
                                      );
                                      showNeoToast(context, 'Befehl kopiert.');
                                    },
                                    icon: const Icon(Icons.copy_rounded, size: 17),
                                  ),
                                  IconButton(
                                    tooltip: 'Bearbeiten',
                                    onPressed: () => _openEditor(sn),
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                  ),
                                  IconButton(
                                    tooltip: 'Löschen',
                                    onPressed: () async {
                                      await widget.controller.deleteSnippet(sn.id);
                                      if (context.mounted) {
                                        showNeoToast(
                                          context,
                                          'Snippet gelöscht.',
                                        );
                                      }
                                    },
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: p.danger,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: p.bgTertiary,
                                  borderRadius: BorderRadius.circular(
                                    NeoRadius.control,
                                  ),
                                  border: Border.all(color: p.border),
                                ),
                                child: SelectableText(
                                  sn.command,
                                  style: TextStyle(
                                    fontFamily: kNeoFontMono,
                                    package: kNeoFontPackage,
                                    fontSize: 12.5,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }
}
