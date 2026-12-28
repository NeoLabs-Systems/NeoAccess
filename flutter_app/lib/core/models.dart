enum HostProtocol {
  ssh('ssh', 'SSH', 22),
  vnc('vnc', 'VNC', 5900),
  ard('ard', 'ARD', 5900),
  proxmox('proxmox', 'Proxmox', 8006),
  jetkvm('jetkvm', 'JetKVM', 443);

  const HostProtocol(this.value, this.label, this.defaultPort);

  final String value;
  final String label;
  final int defaultPort;

  static HostProtocol fromValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final p in values) {
      if (p.value == normalized) return p;
    }
    return HostProtocol.ssh;
  }
}

enum CredentialKind {
  sshKey('ssh_key', 'SSH-Key'),
  password('password', 'Passwort'),
  apiToken('api_token', 'API-Token');

  const CredentialKind(this.value, this.label);

  final String value;
  final String label;

  static CredentialKind fromValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final k in values) {
      if (k.value == normalized) return k;
    }
    return CredentialKind.password;
  }
}

class AccessUser {
  const AccessUser({
    required this.id,
    required this.username,
    required this.email,
    required this.isAdmin,
    required this.createdAt,
  });

  final int id;
  final String username;
  final String email;
  final bool isAdmin;
  final String createdAt;

  factory AccessUser.fromJson(Map<String, dynamic> json) => AccessUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    username: (json['username'] as String?) ?? '',
    email: (json['email'] as String?) ?? '',
    isAdmin: json['isAdmin'] == true,
    createdAt: (json['createdAt'] as String?) ?? '',
  );
}

class HostGroup {
  const HostGroup({
    required this.id,
    required this.name,
    required this.icon,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final String icon;
  final int sortOrder;

  factory HostGroup.fromJson(Map<String, dynamic> json) => HostGroup(
    id: (json['id'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
    icon: (json['icon'] as String?) ?? 'dns',
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
  );
}

class HostItem {
  const HostItem({
    required this.id,
    this.groupId,
    required this.name,
    required this.hostname,
    required this.port,
    required this.protocol,
    required this.username,
    this.credentialId,
    required this.tags,
    required this.notes,
    this.hostKeyFingerprint,
    this.lastConnectedAt,
  });

  final String id;
  final String? groupId;
  final String name;
  final String hostname;
  final int port;
  final HostProtocol protocol;
  final String username;
  final String? credentialId;
  final List<String> tags;
  final String notes;
  final String? hostKeyFingerprint;
  final String? lastConnectedAt;

  String get addressDisplay {
    final userPrefix = username.isNotEmpty ? '$username@' : '';
    final portSuffix = port != protocol.defaultPort ? ':$port' : '';
    return '$userPrefix$hostname$portSuffix';
  }

  factory HostItem.fromJson(Map<String, dynamic> json) => HostItem(
    id: (json['id'] as String?) ?? '',
    groupId: json['groupId'] as String?,
    name: (json['name'] as String?) ?? '',
    hostname: (json['hostname'] as String?) ?? '',
    port: (json['port'] as num?)?.toInt() ?? 22,
    protocol: HostProtocol.fromValue(json['protocol'] as String?),
    username: (json['username'] as String?) ?? '',
    credentialId: json['credentialId'] as String?,
    tags: ((json['tags'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList(),
    notes: (json['notes'] as String?) ?? '',
    hostKeyFingerprint: json['hostKeyFingerprint'] as String?,
    lastConnectedAt: json['lastConnectedAt'] as String?,
  );
}

class VaultCredential {
  const VaultCredential({
    required this.id,
    required this.name,
    required this.kind,
    required this.username,
    required this.hasSecret,
    required this.hasPassphrase,
    this.publicKey,
    this.fingerprint,
    required this.notes,
  });

  final String id;
  final String name;
  final CredentialKind kind;
  final String username;
  final bool hasSecret;
  final bool hasPassphrase;
  final String? publicKey;
  final String? fingerprint;
  final String notes;

  factory VaultCredential.fromJson(Map<String, dynamic> json) =>
      VaultCredential(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        kind: CredentialKind.fromValue(json['kind'] as String?),
        username: (json['username'] as String?) ?? '',
        hasSecret: json['hasSecret'] == true,
        hasPassphrase: json['hasPassphrase'] == true,
        publicKey: json['publicKey'] as String?,
        fingerprint: json['fingerprint'] as String?,
        notes: (json['notes'] as String?) ?? '',
      );
}

class SnippetItem {
  const SnippetItem({
    required this.id,
    required this.name,
    required this.description,
    required this.command,
    required this.tags,
  });

  final String id;
  final String name;
  final String description;
  final String command;
  final List<String> tags;

  factory SnippetItem.fromJson(Map<String, dynamic> json) => SnippetItem(
    id: (json['id'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
    description: (json['description'] as String?) ?? '',
    command: (json['command'] as String?) ?? '',
    tags: ((json['tags'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList(),
  );
}

class HostTestResult {
  const HostTestResult({
    required this.reachable,
    required this.latencyMs,
    this.error,
  });

  final bool reachable;
  final int latencyMs;
  final String? error;

  factory HostTestResult.fromJson(Map<String, dynamic> json) => HostTestResult(
    reachable: json['reachable'] == true,
    latencyMs: (json['latencyMs'] as num?)?.toInt() ?? 0,
    error: json['error'] as String?,
  );
}

class ParsedTarget {
  const ParsedTarget({
    this.protocol,
    this.username,
    this.hostname,
    this.port,
  });

  final HostProtocol? protocol;
  final String? username;
  final String? hostname;
  final int? port;
}

/// Parses quick-connect inputs such as:
/// - `root@192.168.1.50:2222`
/// - `vnc://mac-mini.local:5900`
/// - `ssh ubuntu@server.lan`
ParsedTarget parseQuickTarget(String raw) {
  var text = raw.trim();
  if (text.isEmpty) return const ParsedTarget();

  HostProtocol? protocol;
  if (text.toLowerCase().startsWith('ssh ')) {
    protocol = HostProtocol.ssh;
    text = text.substring(4).trim();
  } else if (text.contains('://')) {
    final idx = text.indexOf('://');
    final scheme = text.substring(0, idx).toLowerCase();
    text = text.substring(idx + 3);
    if (scheme == 'ssh') protocol = HostProtocol.ssh;
    if (scheme == 'vnc') protocol = HostProtocol.vnc;
    if (scheme == 'ard') protocol = HostProtocol.ard;
    if (scheme == 'proxmox' || scheme == 'pve') protocol = HostProtocol.proxmox;
    if (scheme == 'jetkvm' || scheme == 'kvm') protocol = HostProtocol.jetkvm;
  }

  String? username;
  final atIdx = text.indexOf('@');
  if (atIdx > 0) {
    username = text.substring(0, atIdx).trim();
    text = text.substring(atIdx + 1).trim();
  }

  // Strip any path suffix
  final slashIdx = text.indexOf('/');
  if (slashIdx >= 0) {
    text = text.substring(0, slashIdx);
  }

  String hostname = text;
  int? port;
  final colonIdx = text.lastIndexOf(':');
  if (colonIdx > 0 && !text.contains(']')) {
    final maybePort = int.tryParse(text.substring(colonIdx + 1));
    if (maybePort != null && maybePort > 0 && maybePort <= 65535) {
      hostname = text.substring(0, colonIdx);
      port = maybePort;
    }
  }

  return ParsedTarget(
    protocol: protocol,
    username: username,
    hostname: hostname.isEmpty ? null : hostname,
    port: port,
  );
}
