import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../core/widgets.dart';
import '../l10n/gen/app_localizations.dart';
import 'app_controller.dart';

Future<void> showNeoAccessCommandPalette(
  BuildContext context,
  NeoAccessController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _CommandPaletteDialog(controller: controller),
  );
}

class _CommandPaletteDialog extends StatefulWidget {
  const _CommandPaletteDialog({required this.controller});

  final NeoAccessController controller;

  @override
  State<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<_CommandPaletteDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final q = _ctrl.text.trim().toLowerCase();

    final matchingHosts = widget.controller.hosts.where((h) {
      if (q.isEmpty) return true;
      return h.name.toLowerCase().contains(q) ||
          h.hostname.toLowerCase().contains(q) ||
          h.tags.any((tag) => tag.toLowerCase().contains(q));
    }).take(6).toList();

    final matchingSnippets = widget.controller.snippets.where((s) {
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.command.toLowerCase().contains(q);
    }).take(4).toList();

    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.only(top: 72, left: 20, right: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(14),
              child: TextField(
                controller: _ctrl,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: p.accent,
                    size: 20,
                  ),
                  hintText: t.paletteHint,
                ),
              ),
            ),
            Divider(height: 1, color: p.border),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(10),
                children: <Widget>[
                  if (matchingHosts.isNotEmpty) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                      child: Text(
                        t.navServers.toUpperCase(),
                        style: neoSectionEyebrowStyle(p),
                      ),
                    ),
                    for (final h in matchingHosts)
                      ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(NeoRadius.control),
                        ),
                        leading: ProtocolBadge(
                          protocol: h.protocol,
                          compact: true,
                        ),
                        title: Text(h.name),
                        subtitle: Text(
                          h.addressDisplay,
                          style: const TextStyle(
                            fontFamily: kNeoFontMono,
                            package: kNeoFontPackage,
                            fontSize: 12,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.controller.openHostSession(h);
                        },
                      ),
                  ],
                  if (matchingSnippets.isNotEmpty) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                      child: Text(
                        t.navSnippets.toUpperCase(),
                        style: neoSectionEyebrowStyle(p),
                      ),
                    ),
                    for (final s in matchingSnippets)
                      ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(NeoRadius.control),
                        ),
                        leading: Icon(
                          Icons.code_rounded,
                          size: 18,
                          color: p.accent,
                        ),
                        title: Text(s.name),
                        subtitle: Text(
                          s.command,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: kNeoFontMono,
                            package: kNeoFontPackage,
                            fontSize: 11.5,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.controller.runSnippetInActiveConsole(s);
                        },
                      ),
                  ],
                  if (matchingHosts.isEmpty && matchingSnippets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        t.paletteEmpty,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.textMuted),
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
