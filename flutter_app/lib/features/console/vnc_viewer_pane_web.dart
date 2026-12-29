import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

Widget buildPlatformVncViewer(String viewerUrl) {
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
