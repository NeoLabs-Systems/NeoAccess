import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../l10n/gen/app_localizations.dart';

enum ConsoleLink { connecting, connected, failed }

/// Status line above a native console.
class ConsoleStatusBar extends StatelessWidget {
  const ConsoleStatusBar({
    super.key,
    required this.link,
    required this.text,
    required this.onReconnect,
    this.actions = const <Widget>[],
  });

  final ConsoleLink link;
  final String text;
  final VoidCallback onReconnect;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      height: 40,
      padding: const EdgeInsets.only(left: 12, right: 4),
      color: p.bgSecondary,
      child: Row(
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: switch (link) {
                ConsoleLink.connecting => p.warning,
                ConsoleLink.connected => p.success,
                ConsoleLink.failed => p.danger,
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
            ),
          ),
          ...actions,
          IconButton(
            tooltip: AppL10n.of(context).consoleReconnect,
            onPressed: onReconnect,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.refresh_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}
