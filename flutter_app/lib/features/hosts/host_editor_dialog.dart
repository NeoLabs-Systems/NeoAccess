import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';

enum _EditorSection { connection, auth, advanced }

/// Modular, extensible Add/Edit Server dialog split into:
/// 1. Verbindung (Category -> Protocol, Quick-Input, Hostname/Port, Group, Tags)
/// 2. Zugang (Inline Password, SSH Private Key + Passphrase, or API Token)
/// 3. Erweitert (Protocol/Platform-specific config_json options, WoL, Notes)
class HostEditorDialog extends StatefulWidget {
  const HostEditorDialog({
    super.key,
    required this.controller,
    this.existing,
  });

  final NeoAccessController controller;
  final HostItem? existing;

  @override
  State<HostEditorDialog> createState() => _HostEditorDialogState();
}

class _HostEditorDialogState extends State<HostEditorDialog> {
  _EditorSection _section = _EditorSection.connection;

  // Connection fields
  final _quickCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _hostnameCtrl = TextEditingController();
  final _portCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();

  HostCategory _category = HostCategory.remote;
  HostProtocol _protocol = HostProtocol.ssh;
  String? _groupId;

  // Auth fields
  final _usernameCtrl = TextEditingController();
  final _secretCtrl = TextEditingController();
  final _passphraseCtrl = TextEditingController();
  HostAuthType _authType = HostAuthType.password;
  bool _obscureSecret = true;

  // Advanced extensible config fields
  final _startupCmdCtrl = TextEditingController();
  final _jumpHostCtrl = TextEditingController();
  final _keepaliveCtrl = TextEditingController();
  final _proxmoxNodeCtrl = TextEditingController();
  final _proxmoxRealmCtrl = TextEditingController();
  final _wolMacCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _tlsVerify = true;
  bool _vncViewOnly = false;

  bool _saving = false;
  bool _testing = false;
  HostTestResult? _testResult;
  String? _error;

  @override
  void initState() {
    super.initState();
    final h = widget.existing;
    if (h != null) {
      _category = h.category;
      _protocol = h.protocol;
      _nameCtrl.text = h.name;
      _hostnameCtrl.text = h.hostname;
      _portCtrl.text = h.port.toString();
      _groupId = h.groupId;
      _tagsCtrl.text = h.tags.join(', ');

      _usernameCtrl.text = h.username;
      _authType = h.authType;

      final cfg = h.config;
      _startupCmdCtrl.text = (cfg['startupCommand'] as String?) ?? '';
      _jumpHostCtrl.text = (cfg['jumpHost'] as String?) ?? '';
      _keepaliveCtrl.text = (cfg['keepaliveSeconds']?.toString()) ?? '30';
      _proxmoxNodeCtrl.text = (cfg['proxmoxNode'] as String?) ?? '';
      _proxmoxRealmCtrl.text = (cfg['proxmoxRealm'] as String?) ?? 'pam';
      _wolMacCtrl.text = (cfg['wolMac'] as String?) ?? '';
      _tlsVerify = cfg['tlsVerify'] != false;
      _vncViewOnly = cfg['viewOnly'] == true;
      _notesCtrl.text = h.notes;
    } else {
      _portCtrl.text = '22';
      _keepaliveCtrl.text = '30';
      _proxmoxRealmCtrl.text = 'pam';
    }
  }

  @override
  void dispose() {
    _quickCtrl.dispose();
    _nameCtrl.dispose();
    _hostnameCtrl.dispose();
    _portCtrl.dispose();
    _tagsCtrl.dispose();
    _usernameCtrl.dispose();
    _secretCtrl.dispose();
    _passphraseCtrl.dispose();
    _startupCmdCtrl.dispose();
    _jumpHostCtrl.dispose();
    _keepaliveCtrl.dispose();
    _proxmoxNodeCtrl.dispose();
    _proxmoxRealmCtrl.dispose();
    _wolMacCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  List<HostAuthType> _allowedAuthTypes() {
    switch (_protocol) {
      case HostProtocol.ssh:
        return const [HostAuthType.password, HostAuthType.sshKey];
      case HostProtocol.vnc:
      case HostProtocol.ard:
        return const [HostAuthType.password, HostAuthType.none];
      case HostProtocol.proxmox:
        return const [HostAuthType.apiToken, HostAuthType.password];
      case HostProtocol.jetkvm:
        return const [HostAuthType.apiToken, HostAuthType.password, HostAuthType.none];
    }
  }

  void _selectCategory(HostCategory next) {
    if (_category == next) return;
    final protos = HostProtocol.forCategory(next);
    setState(() {
      _category = next;
      _selectProtocolInternal(protos.first);
    });
  }

  void _selectProtocolInternal(HostProtocol proto) {
    final prevDefault = _protocol.defaultPort.toString();
    _protocol = proto;
    _category = proto.category;
    if (_portCtrl.text.trim().isEmpty || _portCtrl.text.trim() == prevDefault) {
      _portCtrl.text = proto.defaultPort.toString();
    }
    final allowed = _allowedAuthTypes();
    if (!allowed.contains(_authType)) {
      _authType = allowed.first;
    }
  }

  void _applyQuickParse(String raw) {
    final parsed = parseQuickTarget(raw);
    setState(() {
      if (parsed.protocol != null) {
        _selectProtocolInternal(parsed.protocol!);
      }
      if (parsed.port != null) {
        _portCtrl.text = parsed.port.toString();
      }
      if (parsed.username != null) {
        _usernameCtrl.text = parsed.username!;
      }
      if (parsed.hostname != null) {
        _hostnameCtrl.text = parsed.hostname!;
        if (_nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = parsed.hostname!;
        }
      }
    });
  }

  Map<String, dynamic> _buildConfigMap() {
    final cfg = <String, dynamic>{};
    if (_protocol == HostProtocol.ssh) {
      if (_startupCmdCtrl.text.trim().isNotEmpty) {
        cfg['startupCommand'] = _startupCmdCtrl.text.trim();
      }
      if (_jumpHostCtrl.text.trim().isNotEmpty) {
        cfg['jumpHost'] = _jumpHostCtrl.text.trim();
      }
      final ka = int.tryParse(_keepaliveCtrl.text.trim());
      if (ka != null && ka > 0) cfg['keepaliveSeconds'] = ka;
    }
    if (_protocol == HostProtocol.vnc || _protocol == HostProtocol.ard) {
      cfg['viewOnly'] = _vncViewOnly;
    }
    if (_protocol == HostProtocol.proxmox) {
      if (_proxmoxNodeCtrl.text.trim().isNotEmpty) {
        cfg['proxmoxNode'] = _proxmoxNodeCtrl.text.trim();
      }
      if (_proxmoxRealmCtrl.text.trim().isNotEmpty) {
        cfg['proxmoxRealm'] = _proxmoxRealmCtrl.text.trim();
      }
      cfg['tlsVerify'] = _tlsVerify;
    }
    if (_protocol == HostProtocol.jetkvm) {
      cfg['tlsVerify'] = _tlsVerify;
    }
    if (_wolMacCtrl.text.trim().isNotEmpty) {
      cfg['wolMac'] = _wolMacCtrl.text.trim();
    }
    return cfg;
  }

  Future<void> _testConnection() async {
    final host = _hostnameCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? _protocol.defaultPort;
    if (host.isEmpty) {
      setState(() => _error = 'Bitte zuerst Hostname oder IP-Adresse eingeben.');
      return;
    }
    setState(() {
      _testing = true;
      _error = null;
      _testResult = null;
    });
    try {
      final res = await widget.controller.api.testRawHost(
        hostname: host,
        port: port,
        protocol: _protocol,
      );
      if (mounted) setState(() => _testResult = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final hostname = _hostnameCtrl.text.trim();
    if (hostname.isEmpty) {
      setState(() {
        _section = _EditorSection.connection;
        _error = 'Hostname oder IP-Adresse ist erforderlich.';
      });
      return;
    }
    final port = int.tryParse(_portCtrl.text.trim()) ?? _protocol.defaultPort;
    if (port < 1 || port > 65535) {
      setState(() {
        _section = _EditorSection.connection;
        _error = 'Port muss zwischen 1 und 65535 liegen.';
      });
      return;
    }

    final tags = _tagsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final payload = <String, dynamic>{
      'category': _category.value,
      'name': _nameCtrl.text.trim().isEmpty ? hostname : _nameCtrl.text.trim(),
      'hostname': hostname,
      'port': port,
      'protocol': _protocol.value,
      'username': _usernameCtrl.text.trim(),
      'authType': _authType.value,
      'groupId': _groupId,
      'config': _buildConfigMap(),
      'tags': tags,
      'notes': _notesCtrl.text.trim(),
    };
    if (_secretCtrl.text.isNotEmpty) {
      payload['authSecret'] = _secretCtrl.text;
    }
    if (_passphraseCtrl.text.isNotEmpty) {
      payload['authPassphrase'] = _passphraseCtrl.text;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.saveHost(
        id: widget.existing?.id,
        payload: payload,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final isEdit = widget.existing != null;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 740),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Dialog Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 16, 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          isEdit ? 'Server bearbeiten' : 'Neuen Server hinzufügen',
                          style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Verbindung, Authentifizierung und erweiterte Optionen konfigurieren.',
                          style: TextStyle(fontSize: 13, color: p.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            // Section Tabs
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SegmentedButton<_EditorSection>(
                segments: const <ButtonSegment<_EditorSection>>[
                  ButtonSegment(
                    value: _EditorSection.connection,
                    icon: Icon(Icons.dns_outlined, size: 16),
                    label: Text('Verbindung'),
                  ),
                  ButtonSegment(
                    value: _EditorSection.auth,
                    icon: Icon(Icons.lock_outline_rounded, size: 16),
                    label: Text('Zugang'),
                  ),
                  ButtonSegment(
                    value: _EditorSection.advanced,
                    icon: Icon(Icons.tune_rounded, size: 16),
                    label: Text('Erweitert'),
                  ),
                ],
                selected: <_EditorSection>{_section},
                onSelectionChanged: (s) => setState(() => _section = s.first),
              ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: p.border),
            // Scrollable Section Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_section == _EditorSection.connection)
                      ..._buildConnectionFields(p, isEdit)
                    else if (_section == _EditorSection.auth)
                      ..._buildAuthFields(p, isEdit)
                    else
                      ..._buildAdvancedFields(p),
                    if (_testResult != null) ...<Widget>[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: (_testResult!.reachable ? p.success : p.danger)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(NeoRadius.control),
                          border: Border.all(
                            color:
                                (_testResult!.reachable ? p.success : p.danger)
                                    .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              _testResult!.reachable
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.error_outline_rounded,
                              size: 18,
                              color: _testResult!.reachable
                                  ? p.success
                                  : p.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _testResult!.reachable
                                    ? 'TCP erreichbar (${_testResult!.latencyMs} ms)'
                                    : (_testResult!.error ?? 'Nicht erreichbar'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: _testResult!.reachable
                                      ? p.success
                                      : p.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: p.danger, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: p.border),
            // Footer Actions
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
              child: Row(
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: _testing || _saving ? null : _testConnection,
                    icon: _testing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.network_check_rounded, size: 17),
                    label: const Text('Verbindung testen'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Abbrechen'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(isEdit ? 'Speichern' : 'Server anlegen'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildConnectionFields(NeoLabsPalette p, bool isEdit) {
    final groups = widget.controller.groups;
    final protos = HostProtocol.forCategory(_category);

    return <Widget>[
      if (!isEdit) ...<Widget>[
        TextField(
          controller: _quickCtrl,
          onChanged: _applyQuickParse,
          style: const TextStyle(
            fontFamily: kNeoFontMono,
            package: kNeoFontPackage,
            fontSize: 13,
          ),
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.bolt_rounded, color: p.accent, size: 18),
            labelText: 'Quick-Eingabe (optional)',
            hintText: 'z.B. root@192.168.1.50:22 oder vnc://mac-studio.local',
          ),
        ),
        const SizedBox(height: 18),
      ],
      Text('KATEGORIE', style: neoSectionEyebrowStyle(p)),
      const SizedBox(height: 8),
      Row(
        children: <Widget>[
          Expanded(
            child: _CategoryTile(
              icon: Icons.terminal_rounded,
              title: 'Direktzugriff',
              subtitle: 'SSH, VNC, Apple Remote Desktop',
              selected: _category == HostCategory.remote,
              onTap: () => _selectCategory(HostCategory.remote),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _CategoryTile(
              icon: Icons.hub_outlined,
              title: 'Plattform & Hardware',
              subtitle: 'Proxmox VE, JetKVM',
              selected: _category == HostCategory.platform,
              onTap: () => _selectCategory(HostCategory.platform),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Text(
        _category == HostCategory.remote ? 'PROTOKOLL' : 'INTEGRATION',
        style: neoSectionEyebrowStyle(p),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: protos.map((proto) {
          return ChoiceChip(
            selected: _protocol == proto,
            label: Text(proto.label),
            onSelected: (_) => setState(() => _selectProtocolInternal(proto)),
          );
        }).toList(),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _nameCtrl,
        decoration: const InputDecoration(
          labelText: 'Anzeigename',
          hintText: 'z.B. Homelab Debian 01',
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: <Widget>[
          Expanded(
            flex: 3,
            child: TextField(
              controller: _hostnameCtrl,
              style: const TextStyle(
                fontFamily: kNeoFontMono,
                package: kNeoFontPackage,
                fontSize: 13.5,
              ),
              decoration: const InputDecoration(
                labelText: 'Hostname / IP-Adresse',
                hintText: '192.168.1.50',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _portCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(
                fontFamily: kNeoFontMono,
                package: kNeoFontPackage,
                fontSize: 13.5,
              ),
              decoration: const InputDecoration(labelText: 'Port'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: <Widget>[
          Expanded(
            child: DropdownButtonFormField<String?>(
              initialValue: groups.any((g) => g.id == _groupId)
                  ? _groupId
                  : null,
              decoration: const InputDecoration(labelText: 'Gruppe'),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Ohne Gruppe'),
                ),
                ...groups.map(
                  (g) => DropdownMenuItem<String?>(
                    value: g.id,
                    child: Text(g.name),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _groupId = v),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _tagsCtrl,
              decoration: const InputDecoration(
                labelText: 'Tags (kommagetrennt)',
                hintText: 'prod, linux',
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildAuthFields(NeoLabsPalette p, bool isEdit) {
    final allowed = _allowedAuthTypes();
    final hasExistingSecret = widget.existing?.hasAuthSecret == true;

    return <Widget>[
      Text('AUTHENTIFIZIERUNG', style: neoSectionEyebrowStyle(p)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: allowed.map((t) {
          return ChoiceChip(
            selected: _authType == t,
            label: Text(t.label),
            onSelected: (_) => setState(() => _authType = t),
          );
        }).toList(),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _usernameCtrl,
        decoration: InputDecoration(
          labelText: _protocol == HostProtocol.proxmox
              ? 'Benutzer / Token-ID'
              : 'Benutzername',
          hintText: _protocol == HostProtocol.proxmox
              ? 'root@pam!neoaccess'
              : 'root',
        ),
      ),
      if (_authType != HostAuthType.none) ...<Widget>[
        const SizedBox(height: 12),
        TextField(
          controller: _secretCtrl,
          obscureText: _authType != HostAuthType.sshKey && _obscureSecret,
          maxLines: _authType == HostAuthType.sshKey ? 6 : 1,
          style: _authType == HostAuthType.sshKey
              ? const TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 12,
                )
              : null,
          decoration: InputDecoration(
            labelText: switch (_authType) {
              HostAuthType.password =>
                isEdit && hasExistingSecret
                    ? 'Neues Passwort (leer lassen zum Behalten)'
                    : 'Passwort',
              HostAuthType.sshKey =>
                isEdit && hasExistingSecret
                    ? 'Neuer SSH Private Key (leer lassen zum Behalten)'
                    : 'SSH Private Key (OpenSSH / PEM)',
              HostAuthType.apiToken =>
                isEdit && hasExistingSecret
                    ? 'Neues API-Token (leer lassen zum Behalten)'
                    : 'API-Token Secret',
              HostAuthType.none => '',
            },
            suffixIcon: _authType != HostAuthType.sshKey
                ? IconButton(
                    onPressed: () =>
                        setState(() => _obscureSecret = !_obscureSecret),
                    icon: Icon(
                      _obscureSecret
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                  )
                : null,
          ),
        ),
      ],
      if (_authType == HostAuthType.sshKey) ...<Widget>[
        const SizedBox(height: 12),
        TextField(
          controller: _passphraseCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Key-Passphrase (optional)',
          ),
        ),
      ],
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.bgTertiary,
          borderRadius: BorderRadius.circular(NeoRadius.control),
          border: Border.all(color: p.border),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.verified_user_outlined, size: 17, color: p.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Zugangsdaten werden auf dem Server mit AES-256-GCM (secretbox) verschlüsselt gespeichert und nie wieder im Klartext an den Browser gesendet.',
                style: TextStyle(fontSize: 12, color: p.textSecondary, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildAdvancedFields(NeoLabsPalette p) {
    return <Widget>[
      if (_protocol == HostProtocol.ssh) ...<Widget>[
        Text('SSH-OPTIONEN', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 10),
        TextField(
          controller: _startupCmdCtrl,
          style: const TextStyle(
            fontFamily: kNeoFontMono,
            package: kNeoFontPackage,
            fontSize: 13,
          ),
          decoration: const InputDecoration(
            labelText: 'Startbefehl beim Verbinden (optional)',
            hintText: 'z.B. tmux attach || tmux new',
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              flex: 2,
              child: TextField(
                controller: _jumpHostCtrl,
                style: const TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 13,
                ),
                decoration: const InputDecoration(
                  labelText: 'Jump-Host / Bastion (optional)',
                  hintText: 'user@bastion.lan:22',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _keepaliveCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Keepalive (Sek.)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
      ],
      if (_protocol == HostProtocol.vnc || _protocol == HostProtocol.ard) ...<Widget>[
        Text('REMOTE-DESKTOP-OPTIONEN', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Nur-Ansicht-Modus (View Only)'),
          subtitle: const Text('Tastatur- und Mauseingaben standardmäßig sperren'),
          value: _vncViewOnly,
          onChanged: (v) => setState(() => _vncViewOnly = v),
        ),
        const SizedBox(height: 12),
      ],
      if (_protocol == HostProtocol.proxmox) ...<Widget>[
        Text('PROXMOX VE OPTIONEN', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _proxmoxNodeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Standard-Node (optional)',
                  hintText: 'pve',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _proxmoxRealmCtrl,
                decoration: const InputDecoration(
                  labelText: 'Realm',
                  hintText: 'pam',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('TLS-Zertifikat prüfen'),
          subtitle: const Text('Bei selbstsignierten Homelab-Zertifikaten deaktivieren'),
          value: _tlsVerify,
          onChanged: (v) => setState(() => _tlsVerify = v),
        ),
        const SizedBox(height: 12),
      ],
      if (_protocol == HostProtocol.jetkvm) ...<Widget>[
        Text('JETKVM OPTIONEN', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('TLS-Zertifikat prüfen'),
          value: _tlsVerify,
          onChanged: (v) => setState(() => _tlsVerify = v),
        ),
        const SizedBox(height: 12),
      ],
      Text('ALLGEMEIN', style: neoSectionEyebrowStyle(p)),
      const SizedBox(height: 10),
      TextField(
        controller: _wolMacCtrl,
        style: const TextStyle(
          fontFamily: kNeoFontMono,
          package: kNeoFontPackage,
          fontSize: 13,
        ),
        decoration: const InputDecoration(
          labelText: 'Wake-on-LAN MAC-Adresse (optional)',
          hintText: 'AA:BB:CC:DD:EE:FF',
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _notesCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Notizen (optional)',
          hintText: 'Standort, Hardware-Infos oder Wartungshinweise',
        ),
      ),
    ];
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(NeoRadius.card),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? p.accentMuted : p.bgTertiary,
          borderRadius: BorderRadius.circular(NeoRadius.card),
          border: Border.all(
            color: selected ? p.accent.withValues(alpha: 0.5) : p.border,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 19,
              color: selected ? p.accent : p.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: p.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
