import 'package:material_ui/material_ui.dart';

Widget buildPlatformSshTerminal(String viewerUrl, String sessionKey) {
  return Center(child: Text('SSH Terminal: $viewerUrl'));
}

void sendTextToSshSession(String sessionKey, String text) {}
