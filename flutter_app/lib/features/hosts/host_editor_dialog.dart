import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../l10n/gen/app_localizations.dart';

enum _EditorSection { connection, auth, advanced }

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

  final _quickCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _hostnameCtrl = TextEditingController();
  final _portCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();

  HostCategory _category = HostCategory.remote;
  HostProtocol _protocol = HostProtocol.ssh;
  final Set<HostProtocol> _selectedProtocols = <HostProtocol>{HostProtocol.ssh};
  final _vncPortCtrl = TextEditingController();
  String? _groupId;

  final _usernameCtrl = TextEditingController();
  final _secretCtrl = TextEditingController();
  final _passphraseCtrl = TextEditingController();
  HostAuthType _authType = HostAuthType.password;
  bool _obscureSecret = true;

  final _startupCmdCtrl = TextEditingController();
  final _jumpHostCtrl = TextEditingController();
  final _keepaliveCtrl = TextEditingController();
  final _proxmoxNodeCtrl = TextEditingController();
  final _proxmoxRealmCtrl = TextEditingController();
  final _proxmoxSshPortCtrl = TextEditingController();
  final _proxmoxSshUserCtrl = TextEditingController();
  final _wolMacCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _tlsVerify = false;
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
      _selectedProtocols
        ..clear()
        ..addAll(h.enabledProtocols);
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
      _proxmoxSshPortCtrl.text = (cfg['sshPort']?.toString()) ?? '22';
      _proxmoxSshUserCtrl.text = (cfg['sshUser'] as String?) ?? '';
      _vncPortCtrl.text = (cfg['vncPort']?.toString()) ?? '5900';
      _wolMacCtrl.text = (cfg['wolMac'] as String?) ?? '';
      _tlsVerify = cfg['tlsVerify'] == true;
      _vncViewOnly = cfg['viewOnly'] == true;
      _notesCtrl.text = h.notes;
    } else {
      _portCtrl.text = '22';
      _keepaliveCtrl.text = '30';
      _proxmoxRealmCtrl.text = 'pam';
      _proxmoxSshPortCtrl.text = '22';
      _vncPortCtrl.text = '5900';
      _tlsVerify = false;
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
    _proxmoxSshPortCtrl.dispose();
    _proxmoxSshUserCtrl.dispose();
    _vncPortCtrl.dispose();
    _wolMacCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  bool _isProtocolAvailable(HostProtocol proto) {
    final extId = proto.requiredExtensionId;
    return extId == null || widget.controller.isExtensionEnabled(extId);
  }

  bool _isSshBacked(HostProtocol proto) =>
      proto == HostProtocol.ssh ||
      proto == HostProtocol.sftp ||
      proto == HostProtocol.docker;

  List<HostAuthType> _allowedAuthTypes() {
    if (_selectedProtocols.contains(HostProtocol.proxmox) ||
        _selectedProtocols.contains(HostProtocol.jetkvm)) {
      return const [HostAuthType.apiToken, HostAuthType.password, HostAuthType.sshKey];
    }
    if (_selectedProtocols.any(_isSshBacked)) {
      return const [HostAuthType.password, HostAuthType.sshKey];
    }
    return const [HostAuthType.password, HostAuthType.none];
  }

  void _selectCategory(HostCategory next) {
    if (_category == next) return;
    final all = HostProtocol.forCategory(next);
    final available = all.where(_isProtocolAvailable).toList();
    final first = available.isNotEmpty ? available.first : all.first;
    setState(() {
      _category = next;
      _selectedProtocols
        ..clear()
        ..add(first);
      _selectProtocolInternal(first);
    });
  }

  void _toggleProtocol(HostProtocol proto) {
    setState(() {
      if (_selectedProtocols.contains(proto)) {
        if (_selectedProtocols.length == 1) return; // keep at least one
        _selectedProtocols.remove(proto);
        if (_protocol == proto) {
          _selectProtocolInternal(_selectedProtocols.first);
        }
      } else {
        _selectedProtocols.add(proto);
        if (proto.category == HostCategory.platform) {
          _category = HostCategory.platform;
        }
      }
      final allowed = _allowedAuthTypes();
      if (!allowed.contains(_authType)) {
        _authType = allowed.first;
      }
    });
  }

  void _selectProtocolInternal(HostProtocol proto) {
    final prevDefault = _protocol.defaultPort.toString();
    _protocol = proto;
    _selectedProtocols.add(proto);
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
    final cfg = <String, dynamic>{
      'protocols': _selectedProtocols.map((p) => p.value).toList(),
    };
    if (_selectedProtocols.any(_isSshBacked)) {
      if (_startupCmdCtrl.text.trim().isNotEmpty) {
        cfg['startupCommand'] = _startupCmdCtrl.text.trim();
      }
      if (_jumpHostCtrl.text.trim().isNotEmpty) {
        cfg['jumpHost'] = _jumpHostCtrl.text.trim();
      }
      final ka = int.tryParse(_keepaliveCtrl.text.trim());
      if (ka != null && ka > 0) cfg['keepaliveSeconds'] = ka;
      if (!_isSshBacked(_protocol)) {
        final sp = int.tryParse(_proxmoxSshPortCtrl.text.trim());
        if (sp != null && sp > 0 && sp <= 65535) cfg['sshPort'] = sp;
      }
    }
    if (_selectedProtocols.contains(HostProtocol.vnc) ||
        _selectedProtocols.contains(HostProtocol.ard)) {
      cfg['viewOnly'] = _vncViewOnly;
      if (_protocol != HostProtocol.vnc && _protocol != HostProtocol.ard) {
        final vp = int.tryParse(_vncPortCtrl.text.trim());
        if (vp != null && vp > 0 && vp <= 65535) cfg['vncPort'] = vp;
      }
    }
    if (_selectedProtocols.contains(HostProtocol.proxmox)) {
      if (_proxmoxNodeCtrl.text.trim().isNotEmpty) {
        cfg['proxmoxNode'] = _proxmoxNodeCtrl.text.trim();
      }
      if (_proxmoxRealmCtrl.text.trim().isNotEmpty) {
        cfg['proxmoxRealm'] = _proxmoxRealmCtrl.text.trim();
      }
      final sp = int.tryParse(_proxmoxSshPortCtrl.text.trim());
      if (sp != null && sp > 0 && sp <= 65535) {
        cfg['sshPort'] = sp;
      }
      if (_proxmoxSshUserCtrl.text.trim().isNotEmpty) {
        cfg['sshUser'] = _proxmoxSshUserCtrl.text.trim();
      }
      cfg['tlsVerify'] = _tlsVerify;
    }
    if (_selectedProtocols.contains(HostProtocol.jetkvm)) {
      cfg['tlsVerify'] = _tlsVerify;
    }
    if (_wolMacCtrl.text.trim().isNotEmpty) {
      cfg['wolMac'] = _wolMacCtrl.text.trim();
    }
    return cfg;
  }

  Future<void> _testConnection() async {
    final t = AppL10n.of(context);
    final host = _hostnameCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? _protocol.defaultPort;
    if (host.isEmpty) {
      setState(() => _error = t.hostEditorValidationRequired);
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
    final t = AppL10n.of(context);
    final hostname = _hostnameCtrl.text.trim();
    if (hostname.isEmpty) {
      setState(() {
        _section = _EditorSection.connection;
        _error = t.hostEditorValidationRequired;
      });
      return;
    }
    final port = int.tryParse(_portCtrl.text.trim()) ?? _protocol.defaultPort;
    if (port < 1 || port > 65535) {
      setState(() {
        _section = _EditorSection.connection;
        _error = '1–65535';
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

  String _authTypeLabel(AppL10n t, HostAuthType type) => switch (type) {
    HostAuthType.password => t.hostEditorAuthPassword,
    HostAuthType.sshKey => t.hostEditorAuthKey,
    HostAuthType.apiToken => t.hostEditorAuthToken,
    HostAuthType.none => t.hostEditorAuthNone,
  };

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final isEdit = widget.existing != null;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 740),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 16, 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      isEdit ? t.hostEditorEditTitle : t.hostEditorAddTitle,
                      style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SegmentedButton<_EditorSection>(
                segments: <ButtonSegment<_EditorSection>>[
                  ButtonSegment(
                    value: _EditorSection.connection,
                    icon: const Icon(Icons.dns_outlined, size: 16),
                    label: Text(t.hostEditorSectionConnection),
                  ),
                  ButtonSegment(
                    value: _EditorSection.auth,
                    icon: const Icon(Icons.lock_outline_rounded, size: 16),
                    label: Text(t.hostEditorSectionAuth),
                  ),
                  ButtonSegment(
                    value: _EditorSection.advanced,
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(t.hostEditorSectionAdvanced),
                  ),
                ],
                selected: <_EditorSection>{_section},
                onSelectionChanged: (s) => setState(() => _section = s.first),
              ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: p.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_section == _EditorSection.connection)
                      ..._buildConnectionFields(p, t, isEdit)
                    else if (_section == _EditorSection.auth)
                      ..._buildAuthFields(p, t, isEdit)
                    else
                      ..._buildAdvancedFields(p, t),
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
                                    ? t.hostsTestOk(_testResult!.latencyMs)
                                    : (_testResult!.error ?? t.hostsTestFailed),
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
                    label: Text(t.hostEditorTestConnection),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: Text(t.commonCancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(isEdit ? t.commonSave : t.commonCreate),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildConnectionFields(
    NeoLabsPalette p,
    AppL10n t,
    bool isEdit,
  ) {
    final groups = widget.controller.groups;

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
            hintText: 'root@192.168.1.50:22 / vnc://mac-studio.local',
          ),
        ),
        const SizedBox(height: 18),
      ],
      Text(t.hostEditorCategory.toUpperCase(), style: neoSectionEyebrowStyle(p)),
      const SizedBox(height: 8),
      Row(
        children: <Widget>[
          Expanded(
            child: _CategoryTile(
              icon: Icons.terminal_rounded,
              title: t.hostEditorCategoryRemote,
              subtitle: _isProtocolAvailable(HostProtocol.sftp)
                  ? 'SSH, SFTP, VNC, ARD'
                  : 'SSH, VNC, ARD',
              selected: _category == HostCategory.remote,
              onTap: () => _selectCategory(HostCategory.remote),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _CategoryTile(
              icon: Icons.hub_outlined,
              title: t.hostEditorCategoryPlatform,
              subtitle: _isProtocolAvailable(HostProtocol.docker)
                  ? 'Proxmox VE, Docker, JetKVM'
                  : 'Proxmox VE, JetKVM',
              selected: _category == HostCategory.platform,
              onTap: () => _selectCategory(HostCategory.platform),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Text(t.hostEditorProtocol.toUpperCase(), style: neoSectionEyebrowStyle(p)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: HostProtocol.values
            .where(
              (proto) =>
                  _isProtocolAvailable(proto) ||
                  _selectedProtocols.contains(proto),
            )
            .map((proto) {
              return FilterChip(
                selected: _selectedProtocols.contains(proto),
                label: Text(proto.label),
                onSelected: (_) => _toggleProtocol(proto),
              );
            })
            .toList(),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _nameCtrl,
        decoration: InputDecoration(
          labelText: t.hostEditorName,
          hintText: 'Homelab Debian 01',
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
              decoration: InputDecoration(
                labelText: t.hostEditorHostname,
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
              decoration: InputDecoration(
                labelText: _selectedProtocols.length > 1
                    ? '${_protocol.shortLabel} ${t.hostEditorPort}'
                    : t.hostEditorPort,
              ),
            ),
          ),
        ],
      ),
      if (_selectedProtocols.length > 1 &&
          ((_selectedProtocols.any(_isSshBacked) && !_isSshBacked(_protocol)) ||
              ((_selectedProtocols.contains(HostProtocol.vnc) ||
                      _selectedProtocols.contains(HostProtocol.ard)) &&
                  _protocol != HostProtocol.vnc &&
                  _protocol != HostProtocol.ard))) ...<Widget>[
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            if (_selectedProtocols.any(_isSshBacked) &&
                !_isSshBacked(_protocol))
              Expanded(
                child: TextField(
                  controller: _proxmoxSshPortCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 13.5,
                  ),
                  decoration: InputDecoration(labelText: t.hostEditorSshPort),
                ),
              ),
            if (_selectedProtocols.any(_isSshBacked) &&
                !_isSshBacked(_protocol) &&
                (_selectedProtocols.contains(HostProtocol.vnc) ||
                    _selectedProtocols.contains(HostProtocol.ard)) &&
                _protocol != HostProtocol.vnc &&
                _protocol != HostProtocol.ard)
              const SizedBox(width: 12),
            if ((_selectedProtocols.contains(HostProtocol.vnc) ||
                    _selectedProtocols.contains(HostProtocol.ard)) &&
                _protocol != HostProtocol.vnc &&
                _protocol != HostProtocol.ard)
              Expanded(
                child: TextField(
                  controller: _vncPortCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 13.5,
                  ),
                  decoration: InputDecoration(
                    labelText: 'VNC / ARD ${t.hostEditorPort}',
                  ),
                ),
              ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      Row(
        children: <Widget>[
          Expanded(
            child: DropdownButtonFormField<String?>(
              initialValue: groups.any((g) => g.id == _groupId)
                  ? _groupId
                  : null,
              decoration: InputDecoration(labelText: t.hostEditorGroup),
              items: <DropdownMenuItem<String?>>[
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(t.hostEditorNoGroup),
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
              decoration: InputDecoration(
                labelText: t.hostEditorTags,
                hintText: 'prod, linux',
              ),
            ),
          ),
        ],
      ),
      if (_selectedProtocols.contains(HostProtocol.proxmox)) ...<Widget>[
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.hostEditorIgnoreTls),
          subtitle: Text(
            t.hostEditorIgnoreTlsDesc,
            style: TextStyle(fontSize: 12, color: p.textSecondary),
          ),
          value: !_tlsVerify,
          onChanged: (ignore) => setState(() => _tlsVerify = !ignore),
        ),
      ],
    ];
  }

  List<Widget> _buildAuthFields(NeoLabsPalette p, AppL10n t, bool isEdit) {
    final allowed = _allowedAuthTypes();
    final hasExistingSecret = widget.existing?.hasAuthSecret == true;

    return <Widget>[
      Text(t.hostEditorAuthMethod.toUpperCase(), style: neoSectionEyebrowStyle(p)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: allowed.map((auth) {
          return ChoiceChip(
            selected: _authType == auth,
            label: Text(_authTypeLabel(t, auth)),
            onSelected: (_) => setState(() => _authType = auth),
          );
        }).toList(),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _usernameCtrl,
        decoration: InputDecoration(
          labelText: _protocol == HostProtocol.proxmox
              ? t.hostEditorTokenId
              : t.hostEditorUsername,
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
              HostAuthType.password => t.hostEditorSecretPassword,
              HostAuthType.sshKey => t.hostEditorSecretKey,
              HostAuthType.apiToken => t.hostEditorSecretToken,
              HostAuthType.none => '',
            },
            helperText: isEdit && hasExistingSecret
                ? t.hostEditorSecretKeepHint
                : null,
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
          decoration: InputDecoration(
            labelText: t.hostEditorPassphrase,
          ),
        ),
      ],
    ];
  }

  List<Widget> _buildAdvancedFields(NeoLabsPalette p, AppL10n t) {
    return <Widget>[
      if (_protocol == HostProtocol.ssh) ...<Widget>[
        Text('SSH', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 10),
        TextField(
          controller: _startupCmdCtrl,
          style: const TextStyle(
            fontFamily: kNeoFontMono,
            package: kNeoFontPackage,
            fontSize: 13,
          ),
          decoration: InputDecoration(
            labelText: t.hostEditorStartupCmd,
            hintText: 'tmux attach || tmux new',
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
                  labelText: 'Jump Host / Bastion',
                  hintText: 'user@bastion.lan:22',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _keepaliveCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t.hostEditorKeepalive,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
      ],
      if (_protocol == HostProtocol.vnc || _protocol == HostProtocol.ard) ...<Widget>[
        Text('VNC / ARD', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('View Only'),
          value: _vncViewOnly,
          onChanged: (v) => setState(() => _vncViewOnly = v),
        ),
        const SizedBox(height: 12),
      ],
      if (_protocol == HostProtocol.proxmox) ...<Widget>[
        Text('PROXMOX VE', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _proxmoxNodeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Node',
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
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _proxmoxSshPortCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t.hostEditorSshPort,
                  hintText: '22',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _proxmoxSshUserCtrl,
                decoration: InputDecoration(
                  labelText: t.hostEditorSshUser,
                  hintText: 'root',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
      if (_protocol == HostProtocol.jetkvm) ...<Widget>[
        Text('JETKVM', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.hostEditorTlsVerify),
          value: _tlsVerify,
          onChanged: (v) => setState(() => _tlsVerify = v),
        ),
        const SizedBox(height: 12),
      ],
      if (widget.controller.isExtensionEnabled('wake-on-lan')) ...<Widget>[
        Text('WAKE-ON-LAN', style: neoSectionEyebrowStyle(p)),
        const SizedBox(height: 10),
        TextField(
          controller: _wolMacCtrl,
          style: const TextStyle(
            fontFamily: kNeoFontMono,
            package: kNeoFontPackage,
            fontSize: 13,
          ),
          decoration: const InputDecoration(
            labelText: 'Wake-on-LAN MAC',
            hintText: 'AA:BB:CC:DD:EE:FF',
          ),
        ),
        const SizedBox(height: 16),
      ],
      Text(t.settingsPageGeneral.toUpperCase(), style: neoSectionEyebrowStyle(p)),
      const SizedBox(height: 10),
      TextField(
        controller: _notesCtrl,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: t.hostEditorNotes,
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
