import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../../core/api_client.dart';

final Map<String, web.HTMLIFrameElement> _sshFrames =
    <String, web.HTMLIFrameElement>{};

Widget buildPlatformSshTerminal({
  required NeoAccessApi api,
  required String hostId,
  required String sessionKey,
  String? initialCommand,
}) {
  final viewerUrl = api.sshViewerUrl(hostId, cmd: initialCommand);
  return HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (Object element) {
      final iframe = element as web.HTMLIFrameElement;
      iframe.src = viewerUrl;
      iframe.style.border = 'none';
      iframe.style.width = '100%';
      iframe.style.height = '100%';
      iframe.allowFullscreen = true;
      _sshFrames[sessionKey] = iframe;
    },
  );
}

void sendTextToSshSession(String sessionKey, String text) {
  final frame = _sshFrames[sessionKey];
  final win = frame?.contentWindow;
  if (win == null) return;
  final payload = <String, Object?>{
    'type': 'neoaccess.send',
    'text': text,
  }.jsify();
  win.postMessage(payload, web.window.location.origin.toJS);
}
