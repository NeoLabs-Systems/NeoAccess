import 'dart:convert';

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

class NeoAccessApi {
  NeoAccessApi({String? baseUrl})
    : _http = createNeoHttpClient(sessionCookieName: 'neoaccess.sid'),
      _baseUrl = _resolveBaseUrl(baseUrl);

  final NeoHttpClient _http;
  final String _baseUrl;

  static String _resolveBaseUrl(String? explicit) {
    if (explicit != null && explicit.trim().isNotEmpty) {
      return explicit.trim().replaceAll(RegExp(r'/+$'), '');
    }
    if (kIsWeb) {
      return Uri.base.origin;
    }
    return 'http://127.0.0.1:8090';
  }

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  /// Builds the WebSocket URI for an SSH session on the same origin.
  Uri sshWebSocketUri(String hostId, {int cols = 100, int rows = 32}) {
    final base = Uri.parse(_baseUrl);
    final wsScheme = base.scheme == 'https' ? 'wss' : 'ws';
    return base.replace(
      scheme: wsScheme,
      path: '/ws/ssh/$hostId',
      queryParameters: <String, String>{
        'cols': cols.toString(),
        'rows': rows.toString(),
      },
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

  Future<AccessUser> login({
    required String username,
    required String password,
  }) async {
    final data = await _json(
      'POST',
      '/api/auth/login',
      body: <String, dynamic>{'username': username, 'password': password},
    );
    return AccessUser.fromJson(data['user'] as Map<String, dynamic>);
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

  // Vault
  Future<List<VaultCredential>> listCredentials() async {
    final data = await _json('GET', '/api/vault/credentials');
    return ((data['credentials'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(VaultCredential.fromJson)
        .toList();
  }

  Future<VaultCredential> createCredential(Map<String, dynamic> payload) async {
    final data = await _json('POST', '/api/vault/credentials', body: payload);
    return VaultCredential.fromJson(data['credential'] as Map<String, dynamic>);
  }

  Future<VaultCredential> updateCredential(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final data = await _json(
      'PUT',
      '/api/vault/credentials/$id',
      body: payload,
    );
    return VaultCredential.fromJson(data['credential'] as Map<String, dynamic>);
  }

  Future<VaultCredential> generateSshKey({
    required String name,
    String username = '',
    String notes = '',
  }) async {
    final data = await _json(
      'POST',
      '/api/vault/generate-key',
      body: <String, dynamic>{
        'name': name,
        'username': username,
        'notes': notes,
      },
    );
    return VaultCredential.fromJson(data['credential'] as Map<String, dynamic>);
  }

  Future<void> deleteCredential(String id) async {
    await _json('DELETE', '/api/vault/credentials/$id');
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

  Future<void> close() => _http.close();
}
