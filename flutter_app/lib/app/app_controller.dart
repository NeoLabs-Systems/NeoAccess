import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/session_store.dart';
import '../features/console/ssh_terminal_pane.dart';

enum AppTab { servers, console, snippets, extensions, admin, settings }

/// Lightweight handle for an open tab in the Console workspace.
/// SSH (`@xterm/xterm`) and VNC/ARD (`HTML5 Canvas`) manage their own direct
/// WebSocket connections inside their embedded viewers for 60fps rendering.
class ConsoleTabSession {
  const ConsoleTabSession({
    required this.id,
    required this.host,
    this.protocolOverride,
    this.initialCommand,
    this.customTitle,
  });

  final String id;
  final HostItem host;
  final HostProtocol? protocolOverride;
  final String? initialCommand;
  final String? customTitle;

  HostProtocol get effectiveProtocol => protocolOverride ?? host.protocol;

  String get tabLabel {
    if (customTitle != null && customTitle!.trim().isNotEmpty) {
      return customTitle!.trim();
    }
    return protocolOverride != null && protocolOverride != host.protocol
        ? '${host.name} (${protocolOverride!.label})'
        : host.name;
  }

  void sendText(String text, {bool execute = false}) {
    final payload = execute && !text.endsWith('\n') ? '$text\r' : text;
    SshTerminalPane.sendToSession(id, payload);
  }
}

/// Single root ChangeNotifier for NeoAccess following NeoLabs Flutter conventions.
class NeoAccessController extends ChangeNotifier {
  NeoAccessController({NeoAccessApi? api, SessionStore? sessionStore})
    : api = api ?? NeoAccessApi(),
      _sessionStore = sessionStore ?? const SessionStore();

  final NeoAccessApi api;
  final SessionStore _sessionStore;
  late final NeoThemeModeController themeController = NeoThemeModeController(
    onPersist: _persistThemeMode,
  );
  late final NeoFestiveController festiveController = NeoFestiveController(
    onPersist: _persistFestiveEnabled,
  );

  static const String _serverPrefsKey = 'neoaccess_server_url';
  static const String _selectedSectionPrefsKey = 'ui.selectedSection';
  static const String _settingsPagePrefsKey = 'ui.settingsPage';
  static const String _adminTabPrefsKey = 'ui.adminTab';

  SharedPreferences? _prefs;
  bool _initializing = true;
  String _previousServer = '';
  bool _serverUnreachable = false;
  bool _needsSetup = false;
  bool _allowRegistration = false;
  AccessUser? _user;
  String _serverVersion = '0.1.0';
  String? _lastError;

  AppTab _activeTab = AppTab.servers;
  String _settingsPage = 'profile';
  String _adminTab = 'users';
  bool _focusMode = false;
  bool _suppressFestive = false;
  Locale? _locale;

  List<HostGroup> _groups = const [];
  List<HostItem> _hosts = const [];
  List<SnippetItem> _snippets = const [];
  List<ExtensionItem> _extensions = const [];
  final Map<String, HostTestResult> _testResults = <String, HostTestResult>{};

  bool _aiServerEnabled = false;
  bool _aiUserEnabled = false;
  bool _aiAvailable = false;
  String _aiModel = 'auto:default';

  final List<ConsoleTabSession> _sessions = <ConsoleTabSession>[];
  String? _activeSessionId;
  int _sessionCounter = 0;

  bool get initializing => _initializing;
  bool get needsSetup => _needsSetup;

  /// Native apps have to be told which server to use before anything else.
  bool get needsServer => api.baseUrl.isEmpty;
  bool get canChangeServer => !kIsWeb;

  /// The saved server did not answer at startup. The session is kept, so
  /// connecting again continues where the user left off.
  bool get serverUnreachable => _serverUnreachable;
  String get serverAddress => api.baseUrl;

  /// The server the user just left, offered again so a typo is easy to fix.
  String get previousServer => _previousServer;
  bool get allowRegistration => _allowRegistration;
  AccessUser? get user => _user;
  bool get isAuthenticated => _user != null;
  String get serverVersion => _serverVersion;
  String? get lastError => _lastError;

  AppTab get activeTab => _activeTab;
  String get settingsPage => _settingsPage;
  String get adminTab => _adminTab;
  bool get focusMode => _focusMode;
  bool get suppressFestive => _suppressFestive;
  Locale? get locale => _locale;

  bool get aiServerEnabled => _aiServerEnabled;
  bool get aiUserEnabled => _aiUserEnabled;
  bool get aiAvailable => _aiAvailable;
  String get aiModel => _aiModel;
  bool get showAssistant => isAuthenticated && _aiServerEnabled && _aiUserEnabled;

  void setFestiveSuppressed(bool suppressed) {
    if (_suppressFestive == suppressed) return;
    _suppressFestive = suppressed;
    notifyListeners();
  }

  bool isExtensionEnabled(String id) {
    for (final e in _extensions) {
      if (e.id == id) return e.enabled;
    }
    return false;
  }

  bool canWakeHost(HostItem host) {
    if (!isExtensionEnabled('wake-on-lan')) return false;
    final mac = (host.config['wolMac'] as String?) ?? '';
    return mac.trim().isNotEmpty;
  }

  void recordReachability(String hostId, bool reachable, int latencyMs) {
    _testResults[hostId] = HostTestResult(
      reachable: reachable,
      latencyMs: latencyMs,
    );
    notifyListeners();
  }

  Future<void> probeAllHosts() async {
    final targets = List<HostItem>.from(_hosts);
    if (targets.isEmpty) return;
    await Future.wait(
      targets.map((h) async {
        try {
          final res = await api.testHost(h.id);
          _testResults[h.id] = res;
        } catch (_) {
          _testResults[h.id] = const HostTestResult(
            reachable: false,
            latencyMs: 0,
          );
        }
      }),
    );
    notifyListeners();
  }

  Future<void> wakeHost(HostItem host) async {
    await api.wakeHost(host.id);
    Future<void>.delayed(const Duration(seconds: 4), () async {
      try {
        final res = await api.testHost(host.id);
        _testResults[host.id] = res;
        notifyListeners();
      } catch (_) {}
    });
  }

  /// Reports whether the Session Recorder extension is currently enabled and
  /// configured to record [protocol].
  bool isRecordingProtocol(HostProtocol protocol) {
    ExtensionItem? rec;
    for (final e in _extensions) {
      if (e.id == 'session-recorder') {
        rec = e;
        break;
      }
    }
    if (rec == null || !rec.enabled) return false;
    if (protocol == HostProtocol.ssh) {
      return rec.config['recordSsh'] != false;
    }
    if (protocol == HostProtocol.vnc || protocol == HostProtocol.ard) {
      return rec.config['recordVnc'] != false;
    }
    return false;
  }

  List<HostGroup> get groups => _groups;
  List<HostItem> get hosts => _hosts;
  List<HostItem> get sshHosts => _hosts
      .where(
        (h) =>
            h.enabledProtocols.contains(HostProtocol.ssh) ||
            h.enabledProtocols.contains(HostProtocol.sftp) ||
            h.enabledProtocols.contains(HostProtocol.docker) ||
            h.enabledProtocols.contains(HostProtocol.proxmox),
      )
      .toList();
  List<SnippetItem> get snippets => _snippets;
  List<ExtensionItem> get extensions => _extensions;
  int get enabledExtensionsCount =>
      _extensions.where((e) => e.enabled).length;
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
    _serverUnreachable = false;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      final savedTheme = prefs.getString('neoaccess_theme_mode');
      await themeController.setMode(parseNeoThemeMode(savedTheme));

      final savedFestive = prefs.get('neoaccess_festive_enabled');
      await festiveController.setEnabled(parseNeoFestiveEnabled(savedFestive));

      final savedLocale = prefs.getString('neoaccess_locale');
      if (savedLocale == 'en' || savedLocale == 'de') {
        _locale = Locale(savedLocale!);
      } else {
        _locale = null;
      }

      _settingsPage = prefs.getString(_settingsPagePrefsKey) ?? 'profile';
      _adminTab = prefs.getString(_adminTabPrefsKey) ?? 'users';

      if (!kIsWeb && needsServer) {
        api.setBaseUrl(prefs.getString(_serverPrefsKey) ?? '');
      }
      if (needsServer) return;
      if (!kIsWeb && (api.sessionCookie ?? '').isEmpty) {
        api.restoreSession(await _sessionStore.read(api.baseUrl));
      }

      _serverVersion = await api.fetchVersion();
      final AuthStatus status;
      try {
        status = await api.fetchAuthStatus();
      } catch (_) {
        _serverUnreachable = !kIsWeb;
        rethrow;
      }
      _needsSetup = status.needsSetup;
      _allowRegistration = status.allowRegistration;
      _user = status.user;
      await _persistSession();
      if (_user != null) {
        _restoreSelectedSectionFromPrefs();
        await refreshWorkspace();
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  /// Keeps the signed-in session on this device, or forgets it once signed out.
  Future<void> _persistSession() async {
    if (kIsWeb) return;
    final cookie = api.sessionCookie ?? '';
    if (isAuthenticated && cookie.isNotEmpty) {
      await _sessionStore.write(api.baseUrl, cookie);
    } else {
      await _sessionStore.clear();
    }
  }

  /// Checks that a NeoAccess server answers at [address], then remembers it and
  /// loads its sign-in state. Throws without changing anything if it does not.
  Future<void> connectToServer(String address) async {
    await api.probeServer(address);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverPrefsKey, address);
    api.setBaseUrl(address);
    await init();
  }

  /// Forgets the server and returns to the server address screen.
  Future<void> changeServer() async {
    if (!canChangeServer) return;
    _previousServer = api.baseUrl;
    api.setBaseUrl('');
    _needsSetup = false;
    _allowRegistration = false;
    _lastError = null;
    _serverUnreachable = false;
    notifyListeners();
    await _sessionStore.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_serverPrefsKey);
  }

  void _restoreSelectedSectionFromPrefs() {
    final raw = _prefs?.getString(_selectedSectionPrefsKey)?.trim() ?? '';
    if (raw.isEmpty) return;
    final restored = AppTab.values.firstWhere(
      (tab) => tab.name == raw,
      orElse: () => AppTab.servers,
    );
    if (restored == AppTab.admin && _user?.isAdmin != true) {
      _activeTab = AppTab.servers;
      return;
    }
    _activeTab = restored;
  }

  Future<void> _persistThemeMode(String encoded) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('neoaccess_theme_mode', encoded);
  }

  Future<void> _persistFestiveEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('neoaccess_festive_enabled', enabled);
  }

  Future<void> setLocale(Locale? next) async {
    if (_locale == next) return;
    _locale = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (next == null) {
      await prefs.remove('neoaccess_locale');
    } else {
      await prefs.setString('neoaccess_locale', next.languageCode);
    }
  }

  void setTab(AppTab tab) {
    if (_activeTab == tab) return;
    _activeTab = tab;
    if (tab != AppTab.console) {
      _focusMode = false;
    }
    _prefs?.setString(_selectedSectionPrefsKey, tab.name);
    notifyListeners();
  }

  void setSettingsPage(String page) {
    if (_settingsPage == page) return;
    _settingsPage = page;
    _prefs?.setString(_settingsPagePrefsKey, page);
  }

  void setAdminTab(String tab) {
    if (_adminTab == tab) return;
    _adminTab = tab;
    _prefs?.setString(_adminTabPrefsKey, tab);
  }

  void toggleFocusMode() {
    _focusMode = !_focusMode;
    notifyListeners();
  }

  Future<bool> login(
    String username,
    String password, {
    String? totpCode,
  }) async {
    final data = await api.login(
      username: username,
      password: password,
      totpCode: totpCode,
    );
    if (data['requiresTotp'] == true) {
      return true;
    }
    _user = AccessUser.fromJson(data['user'] as Map<String, dynamic>);
    _needsSetup = false;
    await _persistSession();
    await refreshWorkspace();
    notifyListeners();
    return false;
  }

  Future<bool> claimQrLogin(String challengeId, String pollToken) async {
    try {
      _user = await api.qrChallengeClaim(challengeId, pollToken);
      _needsSetup = false;
      await _persistSession();
      await refreshWorkspace();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> approveQrLink(String rawLink) async {
    final uri = Uri.tryParse(rawLink.trim());
    final challenge = uri?.queryParameters['challenge']?.trim() ?? '';
    final secret = uri?.queryParameters['secret']?.trim() ?? '';
    if (challenge.isEmpty || secret.isEmpty) {
      throw const FormatException('Invalid QR sign-in link');
    }
    await api.approveQrLogin(challenge, secret);
  }

  void setCurrentUser(AccessUser updated) {
    _user = updated;
    // A password change issues a new session cookie.
    unawaited(_persistSession());
    notifyListeners();
  }

  Future<void> loginWithPasskey({String username = ''}) async {
    final client = createNeoWebAuthnClient();
    final options = await api.beginPasskeyLogin(username: username);
    final assertion = await client.getAssertion(options);
    _user = await api.finishPasskeyLogin(assertion);
    await _persistSession();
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
    await _persistSession();
    await refreshWorkspace();
    notifyListeners();
  }

  Future<void> logout() async {
    _sessions.clear();
    _activeSessionId = null;
    await api.logout();
    _user = null;
    await _persistSession();
    _hosts = const [];
    _groups = const [];
    _snippets = const [];
    _extensions = const [];
    _aiServerEnabled = false;
    _aiUserEnabled = false;
    _aiAvailable = false;
    _activeTab = AppTab.servers;
    _prefs?.setString(_selectedSectionPrefsKey, AppTab.servers.name);
    notifyListeners();
  }

  Future<void> refreshWorkspace() async {
    final results = await Future.wait<Object>([
      api.listGroups(),
      api.listHosts(),
      api.listSnippets(),
      api.listExtensions(),
    ]);
    _groups = results[0] as List<HostGroup>;
    _hosts = results[1] as List<HostItem>;
    _snippets = results[2] as List<SnippetItem>;
    _extensions = results[3] as List<ExtensionItem>;
    await refreshAiStatus();
    notifyListeners();
    probeAllHosts();
  }

  Future<void> refreshAiStatus() async {
    try {
      final st = await api.aiStatus();
      _aiServerEnabled = st['serverEnabled'] == true;
      _aiUserEnabled = st['userEnabled'] == true;
      _aiAvailable = st['available'] == true;
      _aiModel = (st['model'] as String?) ?? 'auto:default';
      notifyListeners();
    } catch (_) {
      // Keep previous AI status if unreachable.
    }
  }

  Future<void> updateUserAiSettings({bool? enabled, String? model}) async {
    final st = await api.updateUserAiSettings(enabled: enabled, model: model);
    _aiServerEnabled = st['serverEnabled'] == true;
    _aiUserEnabled = st['userEnabled'] == true;
    _aiAvailable = st['available'] == true;
    _aiModel = (st['model'] as String?) ?? 'auto:default';
    notifyListeners();
  }

  Future<void> toggleExtension(String id, bool enabled) async {
    final updated = await api.updateExtension(id, enabled: enabled);
    _extensions = _extensions
        .map((e) => e.id == id ? updated : e)
        .toList();
    notifyListeners();
    if (id == 'wake-on-lan' && enabled) {
      probeAllHosts();
    }
  }

  Future<void> saveExtensionConfig(
    String id,
    Map<String, dynamic> config,
  ) async {
    final updated = await api.updateExtension(id, config: config);
    _extensions = _extensions
        .map((e) => e.id == id ? updated : e)
        .toList();
    notifyListeners();
  }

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

  Future<QuickExecResult> quickExecSnippet(String hostId, String command) {
    return api.execCommand(hostId, command);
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

  Future<void> setProxmoxIgnoreTls(HostItem host, bool ignoreTls) async {
    final nextConfig = Map<String, dynamic>.from(host.config);
    nextConfig['tlsVerify'] = !ignoreTls;
    await saveHost(
      id: host.id,
      payload: <String, dynamic>{
        'category': host.category.value,
        'name': host.name,
        'hostname': host.hostname,
        'port': host.port,
        'protocol': host.protocol.value,
        'username': host.username,
        'authType': host.authType.value,
        'groupId': host.groupId,
        'config': nextConfig,
        'tags': host.tags,
        'notes': host.notes,
      },
    );
  }

  void openHostSession(
    HostItem host, {
    HostProtocol? protocolOverride,
    String? initialCommand,
    String? customTitle,
  }) {
    _sessionCounter++;
    final sess = ConsoleTabSession(
      id: 'sess-$_sessionCounter-${host.id}',
      host: host,
      protocolOverride: protocolOverride,
      initialCommand: initialCommand,
      customTitle: customTitle,
    );
    _sessions.add(sess);
    _activeSessionId = sess.id;
    _activeTab = AppTab.console;
    notifyListeners();
  }

  void selectSession(String sessionId) {
    _activeSessionId = sessionId;
    _activeTab = AppTab.console;
    notifyListeners();
  }

  void closeSession(String sessionId) {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return;
    _sessions.removeAt(idx);
    if (_sessions.isEmpty) {
      _activeSessionId = null;
      if (_activeTab == AppTab.console) {
        _focusMode = false;
        _activeTab = AppTab.servers;
      }
    } else if (_activeSessionId == sessionId) {
      final nextIdx = idx >= _sessions.length ? _sessions.length - 1 : idx;
      _activeSessionId = _sessions[nextIdx].id;
    }
    notifyListeners();
  }

  bool runSnippetInActiveConsole(SnippetItem snippet, {bool execute = true}) {
    final active = activeSession;
    if (active == null || active.effectiveProtocol != HostProtocol.ssh) {
      return false;
    }
    active.sendText(snippet.command, execute: execute);
    _activeTab = AppTab.console;
    notifyListeners();
    return true;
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
    _sessions.clear();
    themeController.dispose();
    festiveController.dispose();
    api.close();
    super.dispose();
  }
}
