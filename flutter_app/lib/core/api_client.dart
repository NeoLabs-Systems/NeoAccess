import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:neolabs_flutter/neolabs_flutter.dart';

import 'models.dart';

class AuthStatus {
  const AuthStatus({
    required this.needsSetup,
    required this.allowRegistration,
    required this.authenticated,
    this.user,
  });

  final bool needsSetup;
  final bool allowRegistration;
  final bool authenticated;
  final AccessUser? user;
}

/// The address answered, but not like a NeoAccess server.
class NotNeoAccessServerException implements Exception {
  const NotNeoAccessServerException();
}

class NeoAccessApi implements NeoAccountTransport {
  NeoAccessApi({String? baseUrl})
    : _http = createNeoHttpClient(sessionCookieName: 'neoaccess.sid'),
      _baseUrl = _resolveBaseUrl(baseUrl);

  final NeoHttpClient _http;
  String _baseUrl;

  /// Server origin; empty on native apps until the user has chosen a server.
  String get baseUrl => _baseUrl;

  /// Points the client at [url]. A session never follows to another server.
  void setBaseUrl(String url) {
    final next = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (next == _baseUrl) return;
    _http.clearSession();
    _baseUrl = next;
  }

  /// Throws unless a NeoAccess server answers at [url]. Uses its own client so
  /// the current session cookie is not sent to an address that is only typed.
  Future<void> probeServer(String url) async {
    final client = createNeoHttpClient();
    try {
      final resp = await client
          .send('GET', Uri.parse('$url/api/auth/status'))
          .timeout(const Duration(seconds: 12));
      Object? decoded;
      try {
        decoded = jsonDecode(resp.body);
      } on FormatException {
        decoded = null;
      }
      if (resp.statusCode != 200 ||
          decoded is! Map ||
          decoded['needsSetup'] is! bool ||
          decoded['allowRegistration'] is! bool) {
        throw const NotNeoAccessServerException();
      }
    } finally {
      await client.close();
    }
  }

  late final NeoAccountApi accountApi = NeoAccountApi(this);

  static String _resolveBaseUrl(String? explicit) {
    if (explicit != null && explicit.trim().isNotEmpty) {
      return explicit.trim().replaceAll(RegExp(r'/+$'), '');
    }
    if (kIsWeb) {
      return Uri.base.origin;
    }
    return '';
  }

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  /// Address of a server WebSocket, for native apps that speak it directly.
  Uri socketUri(String path, [Map<String, String>? query]) {
    final uri = _uri(path);
    return uri.replace(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
      queryParameters: query,
    );
  }

  /// Session cookie held by native apps; always null on web.
  String? get sessionCookie => _http.sessionCookie;

  void restoreSession(String? cookie) => _http.restoreSession(cookie);

  @override
  Future<Map<String, dynamic>> json(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) => _json(method, path, body: body);

  @override
  Future<NeoDownload> download(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final resp = await _http.send(
      method,
      _uri(path),
      headers: body != null
          ? const <String, String>{'Content-Type': 'application/json'}
          : null,
      body: body != null ? jsonEncode(body) : null,
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw NeoApiException.fromResponse(
        resp.statusCode,
        resp.body,
        headers: resp.headers,
      );
    }
    final disposition =
        resp.headers['content-disposition'] ??
        resp.headers['Content-Disposition'];
    final mime =
        resp.headers['content-type'] ??
        resp.headers['Content-Type'] ??
        'application/json';
    return NeoDownload(
      bytes: Uint8List.fromList(utf8.encode(resp.body)),
      filename: NeoDownload.filenameFrom(disposition, 'neoaccess-export.json'),
      mimeType: mime,
    );
  }

  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final resp = await _http.send(
      method,
      _uri(path),
      headers: body != null
          ? const <String, String>{'Content-Type': 'application/json'}
          : null,
      body: body != null ? jsonEncode(body) : null,
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw NeoApiException.fromResponse(
        resp.statusCode,
        resp.body,
        headers: resp.headers,
      );
    }
    if (resp.body.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(resp.body);
    return decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{'data': decoded};
  }

  Future<String> fetchVersion() async {
    try {
      final data = await _json('GET', '/api/version');
      return (data['version'] as String?) ?? 'dev';
    } catch (_) {
      return 'dev';
    }
  }

  Future<AuthStatus> fetchAuthStatus() async {
    final data = await _json('GET', '/api/auth/status');
    final rawUser = data['user'];
    return AuthStatus(
      needsSetup: data['needsSetup'] == true,
      allowRegistration: data['allowRegistration'] == true,
      authenticated: data['authenticated'] == true,
      user: rawUser is Map<String, dynamic>
          ? AccessUser.fromJson(rawUser)
          : null,
    );
  }

  Future<AccessUser> register({
    required String username,
    required String email,
    required String password,
  }) async {
    final data = await _json(
      'POST',
      '/api/auth/register',
      body: <String, dynamic>{
        'username': username,
        'email': email,
        'password': password,
      },
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  String sshViewerUrl(String hostId, {String? cmd}) {
    final base = '$_baseUrl/viewer/ssh/$hostId';
    if (cmd == null || cmd.trim().isEmpty) return base;
    return '$base?cmd=${Uri.encodeQueryComponent(cmd.trim())}';
  }

  String vncViewerUrl(String hostId) => '$_baseUrl/viewer/vnc/$hostId';

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    String? totpCode,
  }) async {
    return _json(
      'POST',
      '/api/auth/login',
      body: <String, dynamic>{
        'username': username,
        'password': password,
        if (totpCode != null && totpCode.trim().isNotEmpty)
          'totpCode': totpCode.trim(),
      },
    );
  }

  Future<AccessUser> fetchMe() async {
    final data = await _json('GET', '/api/auth/me');
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<AccessUser> updateDisplayName(String displayName) async {
    final data = await _json(
      'PUT',
      '/api/account/profile',
      body: <String, dynamic>{'displayName': displayName},
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<AccessUser> updateEmail({
    required String email,
    required String currentPassword,
    String code = '',
  }) async {
    final data = await _json(
      'PUT',
      '/api/account/email',
      body: <String, dynamic>{
        'email': email,
        'currentPassword': currentPassword,
        if (code.trim().isNotEmpty) 'code': code.trim(),
      },
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _json(
      'PUT',
      '/api/account/password',
      body: <String, dynamic>{
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
  }

  Future<Map<String, dynamic>> setup2FA(String password) => _json(
    'POST',
    '/api/auth/2fa/setup',
    body: <String, dynamic>{'password': password},
  );

  Future<AccessUser> enable2FA(String code) async {
    final data = await _json(
      'POST',
      '/api/auth/2fa/enable',
      body: <String, dynamic>{'code': code},
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<AccessUser> disable2FA(String password, {String code = ''}) async {
    final data = await _json(
      'POST',
      '/api/auth/2fa/disable',
      body: <String, dynamic>{
        'password': password,
        if (code.trim().isNotEmpty) 'code': code.trim(),
      },
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  // QR-Code Login (neolabs-go/qrlogin)
  Future<Map<String, dynamic>> createQrChallenge({
    Map<String, dynamic>? metadata,
  }) {
    return _json(
      'POST',
      '/api/auth/qr-login/challenge',
      body: <String, dynamic>{
        'requestMetadata':
            metadata ?? const <String, dynamic>{'platform': 'web', 'appMode': 'web'},
      },
    );
  }

  Future<Map<String, dynamic>> qrChallengeStatus(
    String challengeId,
    String pollToken, {
    String? knownStatus,
  }) {
    return _json(
      'POST',
      '/api/auth/qr-login/challenge/$challengeId/status',
      body: <String, dynamic>{
        'token': pollToken,
        if (knownStatus != null && knownStatus.isNotEmpty)
          'knownStatus': knownStatus,
      },
    );
  }

  Future<void> qrChallengeCancel(String challengeId, String pollToken) async {
    await _json(
      'POST',
      '/api/auth/qr-login/challenge/$challengeId/cancel',
      body: <String, dynamic>{'token': pollToken},
    );
  }

  Future<AccessUser> qrChallengeClaim(
    String challengeId,
    String pollToken,
  ) async {
    final data = await _json(
      'POST',
      '/api/auth/qr-login/challenge/$challengeId/claim',
      body: <String, dynamic>{'token': pollToken},
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> resolveQrLogin(
    String challengeId,
    String secret,
  ) {
    return _json(
      'POST',
      '/api/account/qr-login/resolve',
      body: <String, dynamic>{'challengeId': challengeId, 'secret': secret},
    );
  }

  Future<Map<String, dynamic>> approveQrLogin(
    String challengeId,
    String secret,
  ) {
    return _json(
      'POST',
      '/api/account/qr-login/approve',
      body: <String, dynamic>{'challengeId': challengeId, 'secret': secret},
    );
  }

  Future<void> declineQrLogin(String challengeId, String secret) async {
    await _json(
      'POST',
      '/api/account/qr-login/decline',
      body: <String, dynamic>{'challengeId': challengeId, 'secret': secret},
    );
  }

  // Proxmox VE
  Future<List<ProxmoxResource>> listProxmoxResources(String hostId) async {
    final data = await _json('GET', '/api/proxmox/$hostId/resources');
    return ((data['resources'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ProxmoxResource.fromJson)
        .toList();
  }

  Future<void> proxmoxAction({
    required String hostId,
    required String node,
    required String kind,
    required int vmid,
    required String action,
  }) async {
    await _json(
      'POST',
      '/api/proxmox/$hostId/nodes/$node/$kind/$vmid/action',
      body: <String, dynamic>{'action': action},
    );
  }

  // Admin
  Future<Map<String, dynamic>> fetchAdminOverview() =>
      _json('GET', '/api/admin/overview');

  Future<List<AccessUser>> listAdminUsers() async {
    final data = await _json('GET', '/api/admin/users');
    return ((data['users'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AccessUser.fromJson)
        .toList();
  }

  Future<void> createAdminUser({
    required String username,
    required String email,
    required String password,
    required bool isAdmin,
  }) async {
    await _json(
      'POST',
      '/api/admin/users',
      body: <String, dynamic>{
        'username': username,
        'email': email,
        'password': password,
        'isAdmin': isAdmin,
      },
    );
  }

  Future<void> updateAdminUser(int id, Map<String, dynamic> payload) async {
    await _json('PUT', '/api/admin/users/$id', body: payload);
  }

  Future<void> deleteAdminUser(int id) async {
    await _json('DELETE', '/api/admin/users/$id');
  }

  Future<void> updateAdminSettings({required bool allowRegistration}) async {
    await _json(
      'PUT',
      '/api/admin/settings',
      body: <String, dynamic>{'allowRegistration': allowRegistration},
    );
  }

  Future<void> logout() async {
    await _json('POST', '/api/auth/logout');
    _http.clearSession();
  }

  // Hosts & Groups
  Future<List<HostItem>> listHosts() async {
    final data = await _json('GET', '/api/hosts');
    return ((data['hosts'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(HostItem.fromJson)
        .toList();
  }

  Future<HostItem> createHost(Map<String, dynamic> payload) async {
    final data = await _json('POST', '/api/hosts', body: payload);
    return HostItem.fromJson(data['host'] as Map<String, dynamic>);
  }

  Future<HostItem> updateHost(String id, Map<String, dynamic> payload) async {
    final data = await _json('PUT', '/api/hosts/$id', body: payload);
    return HostItem.fromJson(data['host'] as Map<String, dynamic>);
  }

  Future<void> deleteHost(String id) async {
    await _json('DELETE', '/api/hosts/$id');
  }

  Future<HostTestResult> testHost(String id) async {
    final data = await _json('POST', '/api/hosts/$id/test');
    return HostTestResult.fromJson(data);
  }

  Future<ServerStats> fetchHostStats(String id) async {
    final data = await _json('GET', '/api/hosts/$id/stats');
    return ServerStats.fromJson(data);
  }

  Future<HostTestResult> testRawHost({
    required String hostname,
    required int port,
    required HostProtocol protocol,
  }) async {
    final data = await _json(
      'POST',
      '/api/hosts/test',
      body: <String, dynamic>{
        'hostname': hostname,
        'port': port,
        'protocol': protocol.value,
      },
    );
    return HostTestResult.fromJson(data);
  }

  Future<QuickExecResult> execCommand(String hostId, String command) async {
    final data = await _json(
      'POST',
      '/api/hosts/$hostId/exec',
      body: <String, dynamic>{'command': command},
    );
    return QuickExecResult.fromJson(data);
  }

  Future<List<HostGroup>> listGroups() async {
    final data = await _json('GET', '/api/groups');
    return ((data['groups'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(HostGroup.fromJson)
        .toList();
  }

  Future<HostGroup> createGroup(String name, {String icon = 'dns'}) async {
    final data = await _json(
      'POST',
      '/api/groups',
      body: <String, dynamic>{'name': name, 'icon': icon},
    );
    return HostGroup.fromJson(data['group'] as Map<String, dynamic>);
  }

  Future<void> deleteGroup(String id) async {
    await _json('DELETE', '/api/groups/$id');
  }

  // Snippets
  Future<List<SnippetItem>> listSnippets() async {
    final data = await _json('GET', '/api/snippets');
    return ((data['snippets'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SnippetItem.fromJson)
        .toList();
  }

  Future<SnippetItem> createSnippet(Map<String, dynamic> payload) async {
    final data = await _json('POST', '/api/snippets', body: payload);
    return SnippetItem.fromJson(data['snippet'] as Map<String, dynamic>);
  }

  Future<SnippetItem> updateSnippet(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final data = await _json('PUT', '/api/snippets/$id', body: payload);
    return SnippetItem.fromJson(data['snippet'] as Map<String, dynamic>);
  }

  Future<void> deleteSnippet(String id) async {
    await _json('DELETE', '/api/snippets/$id');
  }

  // Extensions
  Future<List<ExtensionItem>> listExtensions() async {
    final data = await _json('GET', '/api/extensions');
    return ((data['extensions'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ExtensionItem.fromJson)
        .toList();
  }

  Future<ExtensionItem> updateExtension(
    String id, {
    bool? enabled,
    Map<String, dynamic>? config,
  }) async {
    final data = await _json(
      'PUT',
      '/api/extensions/$id',
      body: <String, dynamic>{
        'enabled': ?enabled,
        'config': ?config,
      },
    );
    return ExtensionItem.fromJson(data['extension'] as Map<String, dynamic>);
  }

  Future<List<SessionRecordingSummary>> listRecordings() async {
    final data = await _json('GET', '/api/extensions/session-recorder/recordings');
    return ((data['recordings'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SessionRecordingSummary.fromJson)
        .toList();
  }

  Future<SessionRecordingDetail> getRecording(String id) async {
    final data = await _json('GET', '/api/extensions/session-recorder/recordings/$id');
    return SessionRecordingDetail.fromJson(
      data['recording'] as Map<String, dynamic>,
    );
  }

  Future<void> deleteRecording(String id) async {
    await _json('DELETE', '/api/extensions/session-recorder/recordings/$id');
  }

  Future<void> wakeHost(String hostId) async {
    await _json('POST', '/api/extensions/wake-on-lan/wake/$hostId');
  }

  // SFTP File Manager extension
  Future<Map<String, dynamic>> sftpList(
    String hostId, {
    String path = '',
    bool? showHidden,
  }) {
    final q = <String>[
      if (path.isNotEmpty) 'path=${Uri.encodeQueryComponent(path)}',
      if (showHidden != null) 'hidden=${showHidden ? '1' : '0'}',
    ];
    final suffix = q.isEmpty ? '' : '?${q.join('&')}';
    return _json('GET', '/api/extensions/sftp-manager/$hostId/list$suffix');
  }

  Future<Map<String, dynamic>> sftpRead(String hostId, String path) => _json(
    'GET',
    '/api/extensions/sftp-manager/$hostId/read?path=${Uri.encodeQueryComponent(path)}',
  );

  Future<void> sftpWrite(String hostId, String path, String content) async {
    await _json(
      'PUT',
      '/api/extensions/sftp-manager/$hostId/write',
      body: <String, dynamic>{'path': path, 'content': content},
    );
  }

  Future<void> sftpMkdir(String hostId, String path) async {
    await _json(
      'POST',
      '/api/extensions/sftp-manager/$hostId/mkdir',
      body: <String, dynamic>{'path': path},
    );
  }

  Future<void> sftpDelete(String hostId, String path) async {
    await _json(
      'DELETE',
      '/api/extensions/sftp-manager/$hostId/delete?path=${Uri.encodeQueryComponent(path)}',
    );
  }

  String sftpDownloadUrl(String hostId, String path) =>
      '$_baseUrl/api/extensions/sftp-manager/$hostId/download?path=${Uri.encodeQueryComponent(path)}';

  // Docker & Compose Manager extension
  Future<Map<String, dynamic>> dockerOverview(String hostId) =>
      _json('GET', '/api/extensions/docker-manager/$hostId/overview');

  Future<void> dockerAction(
    String hostId,
    String containerId,
    String action,
  ) async {
    await _json(
      'POST',
      '/api/extensions/docker-manager/$hostId/containers/${Uri.encodeComponent(containerId)}/$action',
    );
  }

  Future<String> dockerLogs(
    String hostId,
    String containerId, {
    int tail = 200,
  }) async {
    final data = await _json(
      'GET',
      '/api/extensions/docker-manager/$hostId/containers/${Uri.encodeComponent(containerId)}/logs?tail=$tail',
    );
    return (data['logs'] as String?) ?? '';
  }

  // Broadcast Runner extension
  Future<Map<String, dynamic>> broadcastRun({
    required List<String> hostIds,
    required String command,
  }) => _json(
    'POST',
    '/api/extensions/broadcast-runner/run',
    body: <String, dynamic>{'hostIds': hostIds, 'command': command},
  );

  // Server updates (shared NeoLabs update contract)
  Future<Map<String, dynamic>> updateStatus() => _json('GET', '/api/admin/update');

  Future<Map<String, dynamic>> checkForUpdate() =>
      _json('POST', '/api/admin/update/check');

  Future<Map<String, dynamic>> startUpdate() =>
      _json('POST', '/api/admin/update');

  Future<Map<String, dynamic>> setUpdateChannel(String channel) =>
      _json('PUT', '/api/admin/update/channel', body: <String, dynamic>{'channel': channel});

  // AI Assistant & NeoRouter
  Future<Map<String, dynamic>> aiStatus() => _json('GET', '/api/ai/status');

  Future<Map<String, dynamic>> updateUserAiSettings({
    bool? enabled,
    String? model,
  }) => _json(
    'PUT',
    '/api/ai/settings',
    body: <String, dynamic>{
      'enabled': ?enabled,
      'model': ?model,
    },
  );

  Future<List<Map<String, dynamic>>> aiModels() async {
    final data = await _json('GET', '/api/ai/models');
    return ((data['models'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<Map<String, dynamic>> adminAiConfig() => _json('GET', '/api/admin/ai');

  Future<Map<String, dynamic>> updateAdminAiConfig({
    bool? enabled,
    String? model,
  }) => _json(
    'PUT',
    '/api/admin/ai',
    body: <String, dynamic>{
      'enabled': ?enabled,
      'model': ?model,
    },
  );

  Future<Map<String, dynamic>> neoRouterState() => _json('GET', '/api/neorouter');

  Future<Map<String, dynamic>> connectNeoRouter({
    required String scope,
    required String address,
    String? apiKey,
  }) => _json(
    'POST',
    '/api/neorouter/connect',
    body: <String, dynamic>{
      'scope': scope,
      'address': address,
      if (apiKey != null && apiKey.trim().isNotEmpty) 'apiKey': apiKey.trim(),
    },
  );

  Future<Map<String, dynamic>> neoRouterConnectStatus(String id) =>
      _json('GET', '/api/neorouter/connect/${Uri.encodeComponent(id)}');

  Future<void> disconnectNeoRouter(String scope) async {
    await _json('DELETE', '/api/neorouter/${Uri.encodeComponent(scope)}');
  }

  // neolabs-go/agent/host conversation routes
  Future<Map<String, dynamic>> assistantView() => _json('GET', '/api/assistant');

  Future<Map<String, dynamic>> assistantEvents(int after) =>
      _json('GET', '/api/assistant/events?after=$after');

  Future<void> assistantSend(String text) async {
    await _json(
      'POST',
      '/api/assistant/messages',
      body: <String, dynamic>{'text': text},
    );
  }

  Future<void> assistantDecide(String approvalId, {required bool approve}) async {
    await _json(
      'POST',
      '/api/assistant/approvals/${Uri.encodeComponent(approvalId)}',
      body: <String, dynamic>{'approve': approve},
    );
  }

  Future<void> assistantReset() async {
    await _json('DELETE', '/api/assistant');
  }

  Future<void> assistantStop() async {
    await _json('POST', '/api/assistant/stop');
  }

  // Passkeys (WebAuthn), Forgot Password, and Admin Password Reset
  Future<List<PasskeyItem>> listPasskeys() async {
    final data = await _json('GET', '/api/auth/passkeys');
    return ((data['passkeys'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PasskeyItem.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> beginPasskeyRegister() async {
    final data = await _json('POST', '/api/auth/passkeys/register/begin');
    return (data['options'] as Map<String, dynamic>?) ?? data;
  }

  Future<List<PasskeyItem>> finishPasskeyRegister(
    Map<String, dynamic> response, {
    String label = '',
  }) async {
    final data = await _json(
      'POST',
      '/api/auth/passkeys/register/finish',
      body: <String, dynamic>{'response': response, 'label': label},
    );
    return ((data['passkeys'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PasskeyItem.fromJson)
        .toList();
  }

  Future<List<PasskeyItem>> renamePasskey(int id, String label) async {
    final data = await _json(
      'PATCH',
      '/api/auth/passkeys/$id',
      body: <String, dynamic>{'label': label},
    );
    return ((data['passkeys'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PasskeyItem.fromJson)
        .toList();
  }

  Future<List<PasskeyItem>> deletePasskey(int id) async {
    final data = await _json('DELETE', '/api/auth/passkeys/$id');
    return ((data['passkeys'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PasskeyItem.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> beginPasskeyLogin({String username = ''}) async {
    final data = await _json(
      'POST',
      '/api/auth/passkeys/login/begin',
      body: <String, dynamic>{'username': username},
    );
    return (data['options'] as Map<String, dynamic>?) ?? data;
  }

  Future<AccessUser> finishPasskeyLogin(Map<String, dynamic> response) async {
    final data = await _json(
      'POST',
      '/api/auth/passkeys/login/finish',
      body: <String, dynamic>{'response': response},
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<String> forgotPassword(String account) async {
    final data = await _json(
      'POST',
      '/api/auth/forgot-password',
      body: <String, dynamic>{'account': account},
    );
    return (data['message'] as String?) ??
        'Contact your server administrator to issue a temporary password.';
  }

  Future<String> adminResetPassword(int userId) async {
    final data = await _json('POST', '/api/admin/users/$userId/reset-password');
    return (data['temporaryPassword'] as String?) ?? '';
  }

  // OAuth 2.0 & Connected Apps / API Keys
  Future<Map<String, dynamic>> describeOAuthRequest(String reference) async {
    final data = await _json(
      'GET',
      '/api/oauth/requests/${Uri.encodeComponent(reference.trim())}',
    );
    return (data['request'] as Map<String, dynamic>?) ?? data;
  }

  Future<String?> approveOAuthRequest(
    String reference, {
    required List<String> scopes,
    String? expiresAt,
  }) async {
    final data = await _json(
      'POST',
      '/api/oauth/requests/${Uri.encodeComponent(reference.trim())}/approve',
      body: <String, dynamic>{
        'scopes': scopes,
        if (expiresAt != null && expiresAt.isNotEmpty) 'expiresAt': expiresAt,
      },
    );
    return data['redirect'] as String?;
  }

  Future<String?> denyOAuthRequest(String reference) async {
    final data = await _json(
      'POST',
      '/api/oauth/requests/${Uri.encodeComponent(reference.trim())}/deny',
    );
    return data['redirect'] as String?;
  }

  Future<Map<String, dynamic>> listApiKeys() => _json('GET', '/api/keys');

  Future<Map<String, dynamic>> createApiKey({
    required String name,
    required List<String> scopes,
    String? expiresAt,
  }) => _json(
    'POST',
    '/api/keys',
    body: <String, dynamic>{
      'name': name,
      'scopes': scopes,
      if (expiresAt != null && expiresAt.isNotEmpty) 'expiresAt': expiresAt,
    },
  );

  Future<void> deleteApiKey(String id) async {
    await _json('DELETE', '/api/keys/${Uri.encodeComponent(id)}');
  }

  Future<void> close() => _http.close();
}
