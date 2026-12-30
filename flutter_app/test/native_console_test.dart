import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neoaccess/core/api_client.dart';
import 'package:neoaccess/core/session_store.dart';
import 'package:neoaccess/features/console/ssh_terminal_pane.dart';
import 'package:neoaccess/features/console/vnc_input.dart';
import 'package:neoaccess/features/console/vnc_viewer_pane.dart';
import 'package:neoaccess/l10n/gen/app_localizations.dart';
import 'package:xterm/xterm.dart';

/// Accepts one kind of console WebSocket and records what the app sends.
class _FakeGateway {
  _FakeGateway(this._server, void Function(WebSocket socket) onOpen) {
    _server.listen((request) async {
      requests.add(request.uri);
      cookies.add(request.headers.value('cookie'));
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen(received.add);
      onOpen(socket);
    });
  }

  static Future<_FakeGateway> start(void Function(WebSocket) onOpen) async =>
      _FakeGateway(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), onOpen);

  final HttpServer _server;
  final List<Uri> requests = <Uri>[];
  final List<String?> cookies = <String?>[];
  final List<Object?> received = <Object?>[];

  NeoAccessApi get api =>
      NeoAccessApi(baseUrl: 'http://127.0.0.1:${_server.port}')
        ..restoreSession('neoaccess.sid=abc');

  List<Map<String, dynamic>> get messages => received
      .whereType<String>()
      .map((m) => jsonDecode(m) as Map<String, dynamic>)
      .toList();

  Future<void> close() => _server.close(force: true);
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppL10n.localizationsDelegates,
  supportedLocales: AppL10n.supportedLocales,
  home: Scaffold(body: child),
);

/// Lets real sockets and the widget tree make progress together.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

Future<void> _tearDown(WidgetTester tester, _FakeGateway gateway) async {
  await tester.pumpWidget(const SizedBox());
  // Finish the closing handshake for real, then let its timeouts pass.
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.runAsync(gateway.close);
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  setUp(() => HttpOverrides.global = null);

  test('the session is stored for its own server only', () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    const store = SessionStore();
    await store.write('https://a.example', 'neoaccess.sid=abc');
    expect(await store.read('https://a.example'), 'neoaccess.sid=abc');
    expect(await store.read('https://b.example'), isNull);
    await store.clear();
    expect(await store.read('https://a.example'), isNull);
  });

  test('keys and buttons map to X11 keysyms and RFB masks', () {
    expect(keysymForKey(LogicalKeyboardKey.enter, '\r'), keysymEnter);
    expect(keysymForKey(LogicalKeyboardKey.keyA, 'A'), 0x41);
    expect(keysymForKey(LogicalKeyboardKey.keyC, '\x03'), 0x63);
    expect(keysymForKey(LogicalKeyboardKey.keyE, '€'), 0x010020ac);
    expect(keysymForKey(LogicalKeyboardKey.audioVolumeUp, null), isNull);
    expect(rfbButtonMask(kPrimaryButton), 1);
    expect(rfbButtonMask(kMiddleMouseButton), 2);
    expect(rfbButtonMask(kSecondaryButton), 4);
  });

  testWidgets('SSH: runs a shell over the authenticated WebSocket', (
    tester,
  ) async {
    late WebSocket remote;
    final gateway = (await tester.runAsync(
      () => _FakeGateway.start((socket) {
        remote = socket;
        socket.add('{"type":"status","status":"connected"}');
        // "ü" split across two messages must still arrive as one character.
        socket.add(<int>[0x67, 0x72, 0xc3]);
        socket.add(<int>[0xbc, 0x6e]);
      }),
    ))!;
    await tester.pumpWidget(
      _app(
        SshTerminalPane(
          api: gateway.api,
          hostId: 'h1',
          sessionKey: 's1',
          initialCommand: 'pct enter 100',
        ),
      ),
    );
    final terminal = tester
        .widget<TerminalView>(find.byType(TerminalView))
        .terminal;
    await _until(tester, () => terminal.buffer.getText().contains('grün'));

    final request = gateway.requests.single;
    expect(request.path, '/ws/ssh/h1');
    expect(request.queryParameters['cmd'], 'pct enter 100');
    expect(request.queryParameters['cols'], '${terminal.viewWidth}');
    expect(gateway.cookies.single, 'neoaccess.sid=abc');

    List<int> typed() => gateway.received
        .whereType<List<int>>()
        .expand((bytes) => bytes)
        .toList();
    terminal.textInput('ls');
    SshTerminalPane.sendToSession('s1', ' -l\r');
    await tester.tap(find.text('CTRL'));
    terminal.textInput('c');
    await _until(tester, () => typed().length >= 7);
    expect(utf8.decode(typed()), 'ls -l\r\x03');
    expect(
      gateway.messages.last,
      <String, Object>{
        'type': 'resize',
        'cols': terminal.viewWidth,
        'rows': terminal.viewHeight,
      },
    );

    await tester.runAsync(() => remote.close());
    await _until(
      tester,
      () => find.text('Disconnected').evaluate().isNotEmpty,
    );
    await tester.tap(find.byTooltip('Reconnect'));
    await _until(tester, () => gateway.requests.length == 2);

    await _tearDown(tester, gateway);
  });

  testWidgets('VNC: sends pointer and keys, and stops after a refusal', (
    tester,
  ) async {
    late WebSocket remote;
    final gateway = (await tester.runAsync(
      () => _FakeGateway.start((socket) {
        remote = socket;
        socket.add('{"type":"init","width":800,"height":600,"name":"desk"}');
        socket.add(<int>[1, 0, 0, 0, 0, 0, 0, 8, 0, 8, 1, 2, 3]);
      }),
    ))!;
    await tester.pumpWidget(
      _app(VncViewerPane(api: gateway.api, hostId: 'h2')),
    );
    await _until(tester, () => find.text('desk').evaluate().isNotEmpty);
    // Even a broken tile is acknowledged, or the server stops sending.
    await _until(
      tester,
      () => gateway.messages.any((m) => m['type'] == 'ack'),
    );
    expect(gateway.cookies.single, 'neoaccess.sid=abc');

    final screen = tester.getCenter(find.byType(LayoutBuilder).last);
    gateway.received.clear();
    await tester.tapAt(screen);
    await tester.longPressAt(screen);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _until(tester, () => gateway.messages.length >= 8);
    final pointers = gateway.messages
        .where((m) => m['type'] == 'pointer')
        .toList();
    expect(pointers.map((m) => m['mask']), <int>[0, 1, 0, 0, 4, 0]);
    expect(pointers.first['x'], closeTo(400, 2));
    expect(pointers.first['y'], closeTo(300, 2));
    expect(
      gateway.messages.where((m) => m['type'] == 'key').map((m) => m['keysym']),
      <int>[keysymEnter, keysymEnter],
    );

    gateway.received.clear();
    await tester.dragFrom(screen, const Offset(80, 0));
    await _until(tester, () => gateway.messages.any((m) => m['mask'] == 0));
    expect(gateway.messages.first['x'], closeTo(400, 2));
    expect(gateway.messages.last['x'], greaterThan(450));

    remote.add('{"type":"error","message":"bad password"}');
    await tester.runAsync(() => remote.close());
    await _until(
      tester,
      () => find.text('bad password').evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(seconds: 30));
    expect(gateway.requests, hasLength(1));

    await _tearDown(tester, gateway);
  });
}
