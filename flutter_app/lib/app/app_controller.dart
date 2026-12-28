import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:xterm2/xterm.dart';

import '../core/api_client.dart';
import '../core/models.dart';

enum AppTab { servers, console, vault, snippets, settings }

enum SessionConnectionState { connecting, connected, disconnected, error }

/// Live tab inside the Console workspace. Keeps terminal state alive even while
/// the user switches to Servers, Vault, or Snippets.
class ConsoleTabSession extends ChangeNotifier {
  ConsoleTabSession({
    required this.id,
    required this.host,
    required this.api,
  }) : terminal = Terminal(maxLines: 10000) {
    if (host.protocol == HostProtocol.ssh) {
      terminal.onOutput = _handleTerminalOutput;
      terminal.onResize = _handleTerminalResize;
    }
  }

  final String id;
  final HostItem host;
  final NeoAccessApi api;
  final Terminal terminal;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;

  SessionConnectionState _state = SessionConnectionState.connecting;
  String _statusMessage = 'Verbinde...';
  String? _fingerprint;

  SessionConnectionState get state => _state;
  String get statusMessage => _statusMessage;
  String? get fingerprint => _fingerprint;

  void connect() {
    if (host.protocol != HostProtocol.ssh) {
      _state = SessionConnectionState.connected;
      _statusMessage = '${host.protocol.label} bereit (Vorschau)';
      notifyListeners();
      return;
    }
    _disconnectSocketOnly();
    _state = SessionConnectionState.connecting;
    _statusMessage = 'Verbinde zu ${host.hostname}:${host.port}...';
    notifyListeners();

    final uri = api.sshWebSocketUri(
      host.id,
      cols: terminal.viewWidth > 0 ? terminal.viewWidth : 100,
      rows: terminal.viewHeight > 0 ? terminal.viewHeight : 32,
    );

    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _sub = channel.stream.listen(
        _onMessage,
        onError: (Object err) {
          _state = SessionConnectionState.error;
          _statusMessage = 'Verbindungsfehler: $err';
          terminal.write('\r\n\x1b[31m[NeoAccess] $err\x1b[0m\r\n');
          notifyListeners();
        },
        onDone: () {
          if (_state != SessionConnectionState.error) {
            _state = SessionConnectionState.disconnected;
            _statusMessage = 'Verbindung getrennt';
            terminal.write('\r\n\x1b[33m[NeoAccess] Verbindung beendet.\x1b[0m\r\n');
            notifyListeners();
          }
        },
      );
    } catch (e) {
      _state = SessionConnectionState.error;
      _statusMessage = e.toString();
      notifyListeners();
    }
  }

  void _onMessage(dynamic event) {
    if (event is Uint8List) {
      terminal.write(utf8.decode(event, allowMalformed: true));
      return;
    }
    if (event is List<int>) {
      terminal.write(utf8.decode(event, allowMalformed: true));
      return;
    }
    if (event is String) {
      try {
        final decoded = jsonDecode(event);
        if (decoded is Map<String, dynamic>) {
          final type = decoded['type'] as String?;
          if (type == 'status') {
            final status = decoded['status'] as String?;
            if (status == 'connected') {
              _state = SessionConnectionState.connected;
              _statusMessage = 'Verbunden';
              _fingerprint = decoded['fingerprint'] as String?;
            } else if (status == 'connecting') {
              _state = SessionConnectionState.connecting;
              _statusMessage = (decoded['detail'] as String?) ?? 'Verbinde...';
            } else if (status == 'disconnected') {
              _state = SessionConnectionState.disconnected;
              _statusMessage = 'Getrennt';
            }
            notifyListeners();
            return;
          }
          if (type == 'error') {
            final msg = (decoded['message'] as String?) ?? 'SSH-Fehler';
            _state = SessionConnectionState.error;
            _statusMessage = msg;
            terminal.write('\r\n\x1b[31m[NeoAccess] $msg\x1b[0m\r\n');
            notifyListeners();
            return;
          }
        }
      } catch (_) {
        terminal.write(event);
      }
    }
  }

  void _handleTerminalOutput(String data) {
    final ch = _channel;
    if (ch == null || _state != SessionConnectionState.connected) return;
    ch.sink.add(Uint8List.fromList(utf8.encode(data)));
  }

  void _handleTerminalResize(
    int width,
    int height,
    int pixelWidth,
    int pixelHeight,
  ) {
    final ch = _channel;
    if (ch == null) return;
    ch.sink.add(
      jsonEncode(<String, dynamic>{
        'type': 'resize',
        'cols': width,
        'rows': height,
      }),
    );
  }

  void sendText(String text, {bool execute = false}) {
    final payload = execute && !text.endsWith('\n') ? '$text\r' : text;
    _handleTerminalOutput(payload);
  }

  void _disconnectSocketOnly() {
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _channel = null;
  }

  @override
  void dispose() {
    _disconnectSocketOnly();
    super.dispose();
  }
}

/// Single root ChangeNotifier for NeoAccess following NeoLabs Flutter conventions.
class NeoAccessController extends ChangeNotifier {
  NeoAccessController({NeoAccessApi? api}) : api = api ?? NeoAccessApi();

  final NeoAccessApi api;
  late final NeoThemeModeController themeController = NeoThemeModeController(
    onPersist: _persistThemeMode,
  );

  bool _initializing = true;
  bool _needsSetup = false;
  bool _allowRegistration = false;
  AccessUser? _user;
  String _serverVersion = '0.1.0';
  String? _lastError;

  AppTab _activeTab = AppTab.servers;
  bool _focusMode = false;

  List<HostGroup> _groups = const [];
  List<HostItem> _hosts = const [];
  List<VaultCredential> _credentials = const [];
  List<SnippetItem> _snippets = const [];
  final Map<String, HostTestResult> _testResults = <String, HostTestResult>{};

  final List<ConsoleTabSession> _sessions = <ConsoleTabSession>[];
  String? _activeSessionId;
  int _sessionCounter = 0;

  bool get initializing => _initializing;
  bool get needsSetup => _needsSetup;
  bool get allowRegistration => _allowRegistration;
  AccessUser? get user => _user;
  bool get isAuthenticated => _user != null;
  String get serverVersion => _serverVersion;
  String? get lastError => _lastError;

  AppTab get activeTab => _activeTab;
  bool get focusMode => _focusMode;

  List<HostGroup> get groups => _groups;
  List<HostItem> get hosts => _hosts;
  List<VaultCredential> get credentials => _credentials;
  List<SnippetItem> get snippets => _snippets;
  HostTestResult? testResultFor(String hostId) => _testResults[hostId];

  List<ConsoleTabSession> get sessions => List.unmodifiable(_sessions);
  String? get activeSessionId => _activeSessionId;
  ConsoleTabSession? get activeSession {
    for (final s in _sessions) {
      if (s.id == _activeSessionId) return s;
    }
    return _sessions.isEmpty ? null : _sessions.first;
  }

  Future<void> init() async {
    _initializing = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString('neoaccess_theme_mode');
      await themeController.setMode(parseNeoThemeMode(savedTheme));

      _serverVersion = await api.fetchVersion();
      final status = await api.fetchAuthStatus();
      _needsSetup = status.needsSetup;
      _allowRegistration = status.allowRegistration;
      _user = status.user;
      if (_user != null) {
        await refreshWorkspace();
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> _persistThemeMode(String encoded) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('neoaccess_theme_mode', encoded);
  }

  void setTab(AppTab tab) {
    if (_activeTab == tab) return;
    _activeTab = tab;
    if (tab != AppTab.console) {
      _focusMode = false;
    }
    notifyListeners();
  }

  void toggleFocusMode() {
    _focusMode = !_focusMode;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    _user = await api.login(username: username, password: password);
    _needsSetup = false;
    await refreshWorkspace();
    notifyListeners();
  }

  Future<void> register({
    required String username,
    required String email,
    required String password,
  }) async {
    _user = await api.register(
      username: username,
      email: email,
      password: password,
    );
    _needsSetup = false;
    await refreshWorkspace();
    notifyListeners();
  }

  Future<void> logout() async {
    for (final s in _sessions) {
      s.dispose();
    }
    _sessions.clear();
    _activeSessionId = null;
    await api.logout();
    _user = null;
    _hosts = const [];
    _groups = const [];
    _credentials = const [];
    _snippets = const [];
    _activeTab = AppTab.servers;
    notifyListeners();
  }

  Future<void> refreshWorkspace() async {
    final results = await Future.wait<Object>([
      api.listGroups(),
      api.listHosts(),
      api.listCredentials(),
      api.listSnippets(),
    ]);
    _groups = results[0] as List<HostGroup>;
    _hosts = results[1] as List<HostItem>;
    _credentials = results[2] as List<VaultCredential>;
    _snippets = results[3] as List<SnippetItem>;
    notifyListeners();
  }

  // Host & Group operations
  Future<HostItem> saveHost({
    String? id,
    required Map<String, dynamic> payload,
  }) async {
    final saved = id == null
        ? await api.createHost(payload)
        : await api.updateHost(id, payload);
    await refreshWorkspace();
    return saved;
  }

  Future<void> deleteHost(String id) async {
    await api.deleteHost(id);
    _testResults.remove(id);
    await refreshWorkspace();
  }

  Future<HostTestResult> testHostConnection(String id) async {
    final res = await api.testHost(id);
    _testResults[id] = res;
    notifyListeners();
    return res;
  }

  Future<HostGroup> createGroup(String name) async {
    final group = await api.createGroup(name);
    await refreshWorkspace();
    return group;
  }

  Future<void> deleteGroup(String id) async {
    await api.deleteGroup(id);
    await refreshWorkspace();
  }

  // Vault operations
  Future<VaultCredential> saveCredential({
    String? id,
    required Map<String, dynamic> payload,
  }) async {
    final saved = id == null
        ? await api.createCredential(payload)
        : await api.updateCredential(id, payload);
    await refreshWorkspace();
    return saved;
  }

  Future<VaultCredential> generateSshKey({
    required String name,
    String username = '',
    String notes = '',
  }) async {
    final cred = await api.generateSshKey(
      name: name,
      username: username,
      notes: notes,
    );
    await refreshWorkspace();
    return cred;
  }

  Future<void> deleteCredential(String id) async {
    await api.deleteCredential(id);
    await refreshWorkspace();
  }

  // Snippet operations
  Future<SnippetItem> saveSnippet({
    String? id,
    required Map<String, dynamic> payload,
  }) async {
    final saved = id == null
        ? await api.createSnippet(payload)
        : await api.updateSnippet(id, payload);
    await refreshWorkspace();
    return saved;
  }

  Future<void> deleteSnippet(String id) async {
    await api.deleteSnippet(id);
    await refreshWorkspace();
  }

  // Console session management
  void openHostSession(HostItem host) {
    _sessionCounter++;
    final sess = ConsoleTabSession(
      id: 'sess-$_sessionCounter-${host.id}',
      host: host,
      api: api,
    );
    _sessions.add(sess);
    _activeSessionId = sess.id;
    _activeTab = AppTab.console;
    notifyListeners();
    sess.connect();
  }

  void selectSession(String sessionId) {
    _activeSessionId = sessionId;
    _activeTab = AppTab.console;
    notifyListeners();
  }

  void closeSession(String sessionId) {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return;
    final removed = _sessions.removeAt(idx);
    removed.dispose();
    if (_activeSessionId == sessionId) {
      if (_sessions.isEmpty) {
        _activeSessionId = null;
      } else {
        final nextIdx = idx >= _sessions.length ? _sessions.length - 1 : idx;
        _activeSessionId = _sessions[nextIdx].id;
      }
    }
    notifyListeners();
  }

  bool runSnippetInActiveConsole(SnippetItem snippet, {bool execute = true}) {
    final active = activeSession;
    if (active == null || active.host.protocol != HostProtocol.ssh) {
      return false;
    }
    active.sendText(snippet.command, execute: execute);
    _activeTab = AppTab.console;
    notifyListeners();
    return true;
  }

  VaultCredential? credentialById(String? id) {
    if (id == null) return null;
    for (final c in _credentials) {
      if (c.id == id) return c;
    }
    return null;
  }

  HostGroup? groupById(String? id) {
    if (id == null) return null;
    for (final g in _groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  @override
  void dispose() {
    for (final s in _sessions) {
      s.dispose();
    }
    themeController.dispose();
    api.close();
    super.dispose();
  }
}
