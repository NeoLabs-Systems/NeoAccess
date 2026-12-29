enum HostCategory {
  remote('remote', 'Direktzugriff'),
  platform('platform', 'Plattform & Hardware');

  const HostCategory(this.value, this.label);

  final String value;
  final String label;

  static HostCategory fromValue(String? raw) {
    return (raw ?? '').trim().toLowerCase() == 'platform'
        ? HostCategory.platform
        : HostCategory.remote;
  }
}

enum HostProtocol {
  ssh('ssh', 'SSH', 22, HostCategory.remote),
  sftp('sftp', 'SFTP', 22, HostCategory.remote),
  vnc('vnc', 'VNC', 5900, HostCategory.remote),
  ard('ard', 'Apple Remote Desktop', 5900, HostCategory.remote),
  proxmox('proxmox', 'Proxmox VE', 8006, HostCategory.platform),
  docker('docker', 'Docker', 22, HostCategory.platform),
  jetkvm('jetkvm', 'JetKVM', 443, HostCategory.platform);

  const HostProtocol(this.value, this.label, this.defaultPort, this.category);

  final String value;
  final String label;
  final int defaultPort;
  final HostCategory category;

  String get shortLabel => switch (this) {
    HostProtocol.ssh => 'SSH',
    HostProtocol.sftp => 'SFTP',
    HostProtocol.vnc => 'VNC',
    HostProtocol.ard => 'ARD',
    HostProtocol.proxmox => 'PROXMOX',
    HostProtocol.docker => 'DOCKER',
    HostProtocol.jetkvm => 'JETKVM',
  };

  /// Extension ID required to unlock this protocol, or null for built-in protocols.
  String? get requiredExtensionId => switch (this) {
    HostProtocol.sftp => 'sftp-manager',
    HostProtocol.docker => 'docker-manager',
    _ => null,
  };

  static List<HostProtocol> forCategory(HostCategory cat) =>
      values.where((p) => p.category == cat).toList();

  static HostProtocol fromValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final p in values) {
      if (p.value == normalized) return p;
    }
    return HostProtocol.ssh;
  }
}

enum HostAuthType {
  password('password', 'Passwort'),
  sshKey('ssh_key', 'SSH-Key'),
  apiToken('api_token', 'API-Token'),
  none('none', 'Keine / Lokal');

  const HostAuthType(this.value, this.label);

  final String value;
  final String label;

  static HostAuthType fromValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final t in values) {
      if (t.value == normalized) return t;
    }
    return HostAuthType.password;
  }
}

class AccessUser {
  const AccessUser({
    required this.id,
    required this.username,
    this.displayName = '',
    required this.email,
    required this.isAdmin,
    this.totpEnabled = false,
    this.disabled = false,
    this.mustChangePassword = false,
    required this.createdAt,
  });

  final int id;
  final String username;
  final String displayName;
  final String email;
  final bool isAdmin;
  final bool totpEnabled;
  final bool disabled;
  final bool mustChangePassword;
  final String createdAt;

  String get effectiveName =>
      displayName.trim().isNotEmpty ? displayName.trim() : username;

  factory AccessUser.fromJson(Map<String, dynamic> json) => AccessUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    username: (json['username'] as String?) ?? '',
    displayName: (json['displayName'] as String?) ?? '',
    email: (json['email'] as String?) ?? '',
    isAdmin: json['isAdmin'] == true,
    totpEnabled: json['totpEnabled'] == true,
    disabled: json['disabled'] == true,
    mustChangePassword: json['mustChangePassword'] == true,
    createdAt: (json['createdAt'] as String?) ?? '',
  );
}

class PasskeyItem {
  const PasskeyItem({
    required this.id,
    required this.label,
    required this.rpId,
    this.createdAt,
    this.lastUsedAt,
    this.backedUp = false,
  });

  final int id;
  final String label;
  final String rpId;
  final String? createdAt;
  final String? lastUsedAt;
  final bool backedUp;

  factory PasskeyItem.fromJson(Map<String, dynamic> json) => PasskeyItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    label: (json['label'] as String?) ?? '',
    rpId: (json['rpId'] as String?) ?? '',
    createdAt: json['createdAt'] as String?,
    lastUsedAt: json['lastUsedAt'] as String?,
    backedUp: json['backedUp'] == true,
  );
}

class ProxmoxResource {
  const ProxmoxResource({
    required this.id,
    required this.type,
    required this.node,
    required this.vmid,
    required this.name,
    required this.status,
    required this.cpu,
    required this.maxCpu,
    required this.mem,
    required this.maxMem,
    required this.uptime,
  });

  final String id;
  final String type;
  final String node;
  final int vmid;
  final String name;
  final String status;
  final double cpu;
  final int maxCpu;
  final int mem;
  final int maxMem;
  final int uptime;

  bool get isRunning => status == 'running' || status == 'online';

  factory ProxmoxResource.fromJson(Map<String, dynamic> json) =>
      ProxmoxResource(
        id: (json['id'] as String?) ?? '',
        type: (json['type'] as String?) ?? '',
        node: (json['node'] as String?) ?? '',
        vmid: (json['vmid'] as num?)?.toInt() ?? 0,
        name: (json['name'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'unknown',
        cpu: (json['cpu'] as num?)?.toDouble() ?? 0,
        maxCpu: (json['maxcpu'] as num?)?.toInt() ?? 1,
        mem: (json['mem'] as num?)?.toInt() ?? 0,
        maxMem: (json['maxmem'] as num?)?.toInt() ?? 0,
        uptime: (json['uptime'] as num?)?.toInt() ?? 0,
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
    required this.category,
    required this.name,
    required this.hostname,
    required this.port,
    required this.protocol,
    required this.username,
    required this.authType,
    required this.hasAuthSecret,
    required this.hasAuthPassphrase,
    required this.config,
    required this.tags,
    required this.notes,
    this.hostKeyFingerprint,
    this.lastConnectedAt,
  });

  final String id;
  final String? groupId;
  final HostCategory category;
  final String name;
  final String hostname;
  final int port;
  final HostProtocol protocol;
  final String username;
  final HostAuthType authType;
  final bool hasAuthSecret;
  final bool hasAuthPassphrase;
  final Map<String, dynamic> config;
  final List<String> tags;
  final String notes;
  final String? hostKeyFingerprint;
  final String? lastConnectedAt;

  /// All protocols enabled on this host (multi-select via config["protocols"]),
  /// always including the primary [protocol].
  List<HostProtocol> get enabledProtocols {
    final result = <HostProtocol>[];
    final raw = config['protocols'];
    if (raw is List) {
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          final parsed = HostProtocol.fromValue(item);
          if (!result.contains(parsed)) {
            result.add(parsed);
          }
        }
      }
    }
    if (!result.contains(protocol)) {
      result.insert(0, protocol);
    }
    return result;
  }

  String get addressDisplay {
    final userPrefix = username.isNotEmpty ? '$username@' : '';
    final portSuffix = port != protocol.defaultPort ? ':$port' : '';
    return '$userPrefix$hostname$portSuffix';
  }

  factory HostItem.fromJson(Map<String, dynamic> json) => HostItem(
    id: (json['id'] as String?) ?? '',
    groupId: json['groupId'] as String?,
    category: HostCategory.fromValue(json['category'] as String?),
    name: (json['name'] as String?) ?? '',
    hostname: (json['hostname'] as String?) ?? '',
    port: (json['port'] as num?)?.toInt() ?? 22,
    protocol: HostProtocol.fromValue(json['protocol'] as String?),
    username: (json['username'] as String?) ?? '',
    authType: HostAuthType.fromValue(json['authType'] as String?),
    hasAuthSecret: json['hasAuthSecret'] == true,
    hasAuthPassphrase: json['hasAuthPassphrase'] == true,
    config: (json['config'] is Map<String, dynamic>)
        ? Map<String, dynamic>.from(json['config'] as Map<String, dynamic>)
        : const <String, dynamic>{},
    tags: ((json['tags'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList(),
    notes: (json['notes'] as String?) ?? '',
    hostKeyFingerprint: json['hostKeyFingerprint'] as String?,
    lastConnectedAt: json['lastConnectedAt'] as String?,
  );
}

class SnippetItem {
  const SnippetItem({
    required this.id,
    required this.name,
    required this.description,
    required this.command,
    required this.tags,
    this.hostId,
  });

  final String id;
  final String name;
  final String description;
  final String command;
  final List<String> tags;
  final String? hostId;

  factory SnippetItem.fromJson(Map<String, dynamic> json) {
    final rawHostId = (json['hostId'] as String?)?.trim();
    return SnippetItem(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      command: (json['command'] as String?) ?? '',
      tags: ((json['tags'] as List?) ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      hostId: (rawHostId == null || rawHostId.isEmpty) ? null : rawHostId,
    );
  }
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

class QuickExecResult {
  const QuickExecResult({
    required this.ok,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.durationMs,
  });

  final bool ok;
  final int exitCode;
  final String stdout;
  final String stderr;
  final int durationMs;

  factory QuickExecResult.fromJson(Map<String, dynamic> json) =>
      QuickExecResult(
        ok: json['ok'] == true,
        exitCode: (json['exitCode'] as num?)?.toInt() ?? -1,
        stdout: (json['stdout'] as String?) ?? '',
        stderr: (json['stderr'] as String?) ?? '',
        durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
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

class ServerStats {
  const ServerStats({
    required this.reachable,
    required this.latencyMs,
    this.os = '',
    this.osVersion = '',
    this.hostname = '',
    this.uptime = '',
    this.cpuPercent,
    this.cpuCores = 0,
    this.memUsedBytes = 0,
    this.memTotalBytes = 0,
    this.diskUsedBytes = 0,
    this.diskTotalBytes = 0,
    this.loadAvg = '',
    this.guestsRunning = 0,
    this.guestsTotal = 0,
    this.note = '',
    this.error = '',
  });

  final bool reachable;
  final int latencyMs;
  final String os;
  final String osVersion;
  final String hostname;
  final String uptime;
  final double? cpuPercent;
  final int cpuCores;
  final int memUsedBytes;
  final int memTotalBytes;
  final int diskUsedBytes;
  final int diskTotalBytes;
  final String loadAvg;
  final int guestsRunning;
  final int guestsTotal;
  final String note;
  final String error;

  double? get memPercent =>
      memTotalBytes > 0 ? (memUsedBytes * 100.0 / memTotalBytes).clamp(0, 100) : null;

  double? get diskPercent =>
      diskTotalBytes > 0 ? (diskUsedBytes * 100.0 / diskTotalBytes).clamp(0, 100) : null;

  factory ServerStats.fromJson(Map<String, dynamic> j) => ServerStats(
    reachable: j['reachable'] == true,
    latencyMs: (j['latencyMs'] as num?)?.toInt() ?? 0,
    os: (j['os'] as String?) ?? '',
    osVersion: (j['osVersion'] as String?) ?? '',
    hostname: (j['hostname'] as String?) ?? '',
    uptime: (j['uptime'] as String?) ?? '',
    cpuPercent: (j['cpuPercent'] as num?)?.toDouble(),
    cpuCores: (j['cpuCores'] as num?)?.toInt() ?? 0,
    memUsedBytes: (j['memUsedBytes'] as num?)?.toInt() ?? 0,
    memTotalBytes: (j['memTotalBytes'] as num?)?.toInt() ?? 0,
    diskUsedBytes: (j['diskUsedBytes'] as num?)?.toInt() ?? 0,
    diskTotalBytes: (j['diskTotalBytes'] as num?)?.toInt() ?? 0,
    loadAvg: (j['loadAvg'] as String?) ?? '',
    guestsRunning: (j['guestsRunning'] as num?)?.toInt() ?? 0,
    guestsTotal: (j['guestsTotal'] as num?)?.toInt() ?? 0,
    note: (j['note'] as String?) ?? '',
    error: (j['error'] as String?) ?? '',
  );
}

class ExtensionConfigField {
  const ExtensionConfigField({
    required this.key,
    required this.label,
    required this.description,
    required this.type,
    required this.defaultValue,
    required this.options,
  });

  final String key;
  final String label;
  final String description;
  final String type;
  final Object? defaultValue;
  final List<String> options;

  factory ExtensionConfigField.fromJson(Map<String, dynamic> j) =>
      ExtensionConfigField(
        key: (j['key'] as String?) ?? '',
        label: (j['label'] as String?) ?? '',
        description: (j['description'] as String?) ?? '',
        type: (j['type'] as String?) ?? 'string',
        defaultValue: j['defaultValue'],
        options: ((j['options'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class ExtensionItem {
  const ExtensionItem({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.version,
    required this.author,
    required this.icon,
    required this.hasWorkspace,
    required this.workspaceLabel,
    required this.workspaceIcon,
    required this.enabled,
    required this.capabilities,
    required this.configSchema,
    required this.config,
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final String version;
  final String author;
  final String icon;
  final bool hasWorkspace;
  final String workspaceLabel;
  final String workspaceIcon;
  final bool enabled;
  final List<String> capabilities;
  final List<ExtensionConfigField> configSchema;
  final Map<String, dynamic> config;

  factory ExtensionItem.fromJson(Map<String, dynamic> j) => ExtensionItem(
    id: (j['id'] as String?) ?? '',
    name: (j['name'] as String?) ?? '',
    description: (j['description'] as String?) ?? '',
    category: (j['category'] as String?) ?? '',
    version: (j['version'] as String?) ?? '1.0.0',
    author: (j['author'] as String?) ?? 'NeoLabs',
    icon: (j['icon'] as String?) ?? 'extension',
    hasWorkspace: j['hasWorkspace'] == true,
    workspaceLabel: (j['workspaceLabel'] as String?) ?? '',
    workspaceIcon: (j['workspaceIcon'] as String?) ?? 'open_in_new',
    enabled: j['enabled'] == true,
    capabilities: ((j['capabilities'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList(),
    configSchema: ((j['configSchema'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ExtensionConfigField.fromJson)
        .toList(),
    config: (j['config'] is Map<String, dynamic>)
        ? Map<String, dynamic>.from(j['config'] as Map<String, dynamic>)
        : const <String, dynamic>{},
  );
}

class SessionRecordingSummary {
  const SessionRecordingSummary({
    required this.id,
    required this.hostId,
    required this.hostName,
    required this.protocol,
    required this.cols,
    required this.rows,
    required this.startedAt,
    required this.endedAt,
    required this.durationMs,
    required this.eventCount,
    required this.sizeBytes,
  });

  final String id;
  final String hostId;
  final String hostName;
  final String protocol;
  final int cols;
  final int rows;
  final String startedAt;
  final String endedAt;
  final int durationMs;
  final int eventCount;
  final int sizeBytes;

  factory SessionRecordingSummary.fromJson(Map<String, dynamic> j) =>
      SessionRecordingSummary(
        id: (j['id'] as String?) ?? '',
        hostId: (j['hostId'] as String?) ?? '',
        hostName: (j['hostName'] as String?) ?? '',
        protocol: (j['protocol'] as String?) ?? 'ssh',
        cols: (j['cols'] as num?)?.toInt() ?? 100,
        rows: (j['rows'] as num?)?.toInt() ?? 32,
        startedAt: (j['startedAt'] as String?) ?? '',
        endedAt: (j['endedAt'] as String?) ?? '',
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
        eventCount: (j['eventCount'] as num?)?.toInt() ?? 0,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
      );
}

class SessionRecordingFrame {
  const SessionRecordingFrame({
    required this.offsetMs,
    required this.stream,
    required this.data,
  });

  final int offsetMs;
  final String stream;
  final String data;

  factory SessionRecordingFrame.fromJson(Map<String, dynamic> j) =>
      SessionRecordingFrame(
        offsetMs: (j['t'] as num?)?.toInt() ?? 0,
        stream: (j['s'] as String?) ?? 'o',
        data: (j['d'] as String?) ?? '',
      );
}

class SessionRecordingDetail {
  const SessionRecordingDetail({
    required this.summary,
    required this.events,
  });

  final SessionRecordingSummary summary;
  final List<SessionRecordingFrame> events;

  factory SessionRecordingDetail.fromJson(Map<String, dynamic> j) =>
      SessionRecordingDetail(
        summary: SessionRecordingSummary.fromJson(j),
        events: ((j['events'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SessionRecordingFrame.fromJson)
            .toList(),
      );
}

