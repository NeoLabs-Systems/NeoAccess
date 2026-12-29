import 'package:material_ui/material_ui.dart';

import 'vnc_viewer_pane_stub.dart'
    if (dart.library.js_interop) 'vnc_viewer_pane_web.dart';

/// Embeds the server-hosted HTML5 Canvas VNC/ARD viewer (`/viewer/vnc/{hostId}`)
/// on Web, and falls back gracefully on non-web platforms.
class VncViewerPane extends StatelessWidget {
  const VncViewerPane({super.key, required this.viewerUrl});

  final String viewerUrl;

  @override
  Widget build(BuildContext context) => buildPlatformVncViewer(viewerUrl);
}
