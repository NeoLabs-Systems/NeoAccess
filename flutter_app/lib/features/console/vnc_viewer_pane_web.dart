import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../../core/api_client.dart';

Widget buildPlatformVncViewer({
  required NeoAccessApi api,
  required String hostId,
}) {
  final viewerUrl = api.vncViewerUrl(hostId);
  return HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (Object element) {
      final iframe = element as web.HTMLIFrameElement;
      iframe.src = viewerUrl;
      iframe.style.border = 'none';
      iframe.style.width = '100%';
      iframe.style.height = '100%';
      iframe.allowFullscreen = true;
    },
  );
}
