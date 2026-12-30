import 'package:neolabs_flutter/neolabs_flutter.dart' show neoClientHeader;
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/api_client.dart';

/// Opens a console WebSocket with the app's session. Browsers attach the
/// cookie themselves; native apps have to send it.
WebSocketChannel openNativeSocket(
  NeoAccessApi api,
  String path, [
  Map<String, String>? query,
]) => IOWebSocketChannel.connect(
  api.socketUri(path, query),
  headers: <String, String>{
    'Cookie': api.sessionCookie ?? '',
    neoClientHeader: 'native',
  },
  pingInterval: const Duration(seconds: 20),
  connectTimeout: const Duration(seconds: 15),
);
