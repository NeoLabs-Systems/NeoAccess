import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'ssh_terminal_pane_native.dart'
    if (dart.library.js_interop) 'ssh_terminal_pane_web.dart';

/// An interactive SSH session: the server's `@xterm/xterm` viewer on Web, a
/// native terminal on the same WebSocket everywhere else.
class SshTerminalPane extends StatelessWidget {
  const SshTerminalPane({
    super.key,
    required this.api,
    required this.hostId,
    required this.sessionKey,
    this.initialCommand,
  });

  final NeoAccessApi api;
  final String hostId;
  final String sessionKey;
  final String? initialCommand;

  static void sendToSession(String sessionKey, String text) {
    sendTextToSshSession(sessionKey, text);
  }

  @override
  Widget build(BuildContext context) => buildPlatformSshTerminal(
    api: api,
    hostId: hostId,
    sessionKey: sessionKey,
    initialCommand: initialCommand,
  );
}
