import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neoaccess/app/app_controller.dart';
import 'package:neoaccess/core/api_client.dart';
import 'package:neoaccess/core/models.dart';
import 'package:neoaccess/core/server_address.dart';
import 'package:neoaccess/core/session_store.dart';
import 'package:neoaccess/features/auth/auth_screen.dart';
import 'package:neoaccess/features/auth/server_setup_screen.dart';
import 'package:neoaccess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApi extends NeoAccessApi {
  Object? probeError;
  final List<String> probed = <String>[];

  @override
  Future<void> probeServer(String url) async {
    probed.add(url);
    if (probeError != null) throw probeError!;
  }

  @override
  Future<String> fetchVersion() async => 'test';

  bool offline = false;

  @override
  Future<AuthStatus> fetchAuthStatus() async {
    if (offline) throw const SocketException('offline');
    return AuthStatus(
      needsSetup: false,
      allowRegistration: false,
      authenticated: sessionCookie != null,
      user: sessionCookie == null
          ? null
          : AccessUser.fromJson(<String, dynamic>{'id': 1, 'username': 'neo'}),
    );
  }

  @override
  Future<Map<String, dynamic>> createQrChallenge({
    Map<String, dynamic>? metadata,
  }) async =>
      throw const FormatException('no QR in tests');
}

void main() {
  test('normalizes typed and pasted addresses', () {
    const cases = <String, String?>{
      'access.example.com': 'https://access.example.com',
      ' HTTPS://Access.Example.com/app/ ': 'https://access.example.com',
      'https://x.example/neo/app/login?a=1#b': 'https://x.example/neo',
      '192.168.1.20:8090/app': 'http://192.168.1.20:8090',
      'localhost:8090': 'http://localhost:8090',
      '100.101.2.3:8090': 'http://100.101.2.3:8090',
      '172.32.0.4': 'https://172.32.0.4',
      'http://203.0.113.5:8090': 'http://203.0.113.5:8090',
      '': null,
      'not a host': null,
      'ftp://example.com': null,
      'https://user:pw@example.com': null,
    };
    cases.forEach((input, want) {
      expect(normalizeServerAddress(input), want, reason: input);
    });
  });

  group('probe', () {
    // testWidgets below installs a client that answers 400 to everything.
    setUp(() => HttpOverrides.global = null);

    Future<void> probe(int status, String body) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) {
        expect(req.uri.path, '/api/auth/status');
        req.response.statusCode = status;
        req.response.write(body);
        req.response.close();
      });
      try {
        await NeoAccessApi().probeServer('http://127.0.0.1:${server.port}');
      } finally {
        await server.close(force: true);
      }
    }

    test('accepts NeoAccess only', () async {
      await probe(
        200,
        jsonEncode({'needsSetup': false, 'allowRegistration': false}),
      );
      for (final (status, body) in <(int, String)>[
        (200, '<html></html>'),
        (200, '{"hasUser":true}'),
        (404, '{}'),
      ]) {
        await expectLater(
          probe(status, body),
          throwsA(isA<NotNeoAccessServerException>()),
        );
      }
    });
  });

  testWidgets('asks for the server, remembers it and lets you change it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'neoaccess_locale': 'en',
      'neoaccess_festive_enabled': false,
    });
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final api = _FakeApi();
    final controller = NeoAccessController(api: api);
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(NeoAccessApp(controller: controller));
    await settle();
    expect(find.byType(ServerSetupScreen), findsOneWidget);
    expect(find.byType(AuthScreen), findsNothing);

    api.probeError = const NotNeoAccessServerException();
    await tester.enterText(find.byType(EditableText), '192.168.1.20:8090');
    await tester.tap(find.text('Connect'));
    await settle();
    expect(find.textContaining('not a NeoAccess server'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('neoaccess_server_url'), isNull);

    api.probeError = null;
    await tester.tap(find.text('Connect'));
    await settle();
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(api.baseUrl, 'http://192.168.1.20:8090');
    expect(prefs.getString('neoaccess_server_url'), 'http://192.168.1.20:8090');

    final restarted = NeoAccessController(api: _FakeApi());
    await restarted.init();
    expect(restarted.serverAddress, 'http://192.168.1.20:8090');

    await tester.ensureVisible(find.text('Change server'));
    await tester.tap(find.text('Change server'));
    await settle();
    expect(find.byType(ServerSetupScreen), findsOneWidget);
    expect(prefs.getString('neoaccess_server_url'), isNull);
    expect(find.text('http://192.168.1.20:8090'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    restarted.dispose();
  });

  test('a saved session survives a restart and an unreachable server', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const server = 'https://access.example.com';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'neoaccess_server_url': server,
    });
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await const SessionStore().write(server, 'neoaccess.sid=abc');

    final api = _FakeApi()..offline = true;
    final controller = NeoAccessController(api: api);
    await controller.init();
    expect(controller.serverUnreachable, isTrue);
    expect(await const SessionStore().read(server), 'neoaccess.sid=abc');

    api.offline = false;
    await controller.connectToServer(server);
    expect(controller.serverUnreachable, isFalse);
    expect(controller.isAuthenticated, isTrue);

    await controller.changeServer();
    expect(await const SessionStore().read(server), isNull);
    expect(api.sessionCookie, isNull);
    controller.dispose();
  });
}
