import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'vnc_viewer_pane_native.dart'
    if (dart.library.js_interop) 'vnc_viewer_pane_web.dart';

/// A VNC/ARD desktop: the server's HTML5 Canvas viewer on Web, a native canvas
/// on the same WebSocket everywhere else.
class VncViewerPane extends StatelessWidget {
  const VncViewerPane({super.key, required this.api, required this.hostId});

  final NeoAccessApi api;
  final String hostId;

  @override
  Widget build(BuildContext context) =>
      buildPlatformVncViewer(api: api, hostId: hostId);
}
