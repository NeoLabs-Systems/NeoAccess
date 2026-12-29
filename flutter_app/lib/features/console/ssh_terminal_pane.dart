import 'package:material_ui/material_ui.dart';

import 'ssh_terminal_pane_stub.dart'
    if (dart.library.js_interop) 'ssh_terminal_pane_web.dart';

/// Embeds the industry-standard `@xterm/xterm` SSH terminal viewer
/// (`/viewer/ssh/{hostId}`) on Web, with a clean postMessage bridge for snippets.
class SshTerminalPane extends StatelessWidget {
  const SshTerminalPane({
    super.key,
    required this.viewerUrl,
    required this.sessionKey,
  });

  final String viewerUrl;
  final String sessionKey;

  static void sendToSession(String sessionKey, String text) {
    sendTextToSshSession(sessionKey, text);
  }

  @override
  Widget build(BuildContext context) =>
      buildPlatformSshTerminal(viewerUrl, sessionKey);
}
