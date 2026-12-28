import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';

/// Quick-Add / Edit Server dialog with smart connection-string parsing
/// (e.g. `root@192.168.1.50:2222`) and inline TCP reachability test.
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
  final _quickCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _hostnameCtrl = TextEditingController();
  final _portCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  HostProtocol _protocol = HostProtocol.ssh;
  String? _groupId;
  String? _credentialId;

  bool _saving = false;
  bool _testing = false;
  HostTestResult? _testResult;
  String? _error;

  @override
  void initState() {
    super.initState();
    final h = widget.existing;
    if (h != null) {
      _nameCtrl.text = h.name;
      _hostnameCtrl.text = h.hostname;
      _portCtrl.text = h.port.toString();
      _usernameCtrl.text = h.username;
      _tagsCtrl.text = h.tags.join(', ');
      _notesCtrl.text = h.notes;
      _protocol = h.protocol;
      _groupId = h.groupId;
      _credentialId = h.credentialId;
    } else {
      _portCtrl.text = '22';
    }
  }

  @override
  void dispose() {
    _quickCtrl.dispose();
    _nameCtrl.dispose();
    _hostnameCtrl.dispose();
    _portCtrl.dispose();
    _usernameCtrl.dispose();
    _tagsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _applyQuickParse(String raw) {
    final parsed = parseQuickTarget(raw);
    setState(() {
      if (parsed.protocol != null) {
        _protocol = parsed.protocol!;
        _portCtrl.text = (parsed.port ?? _protocol.defaultPort).toString();
      } else if (parsed.port != null) {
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
      setState(() => _error = 'Hostname oder IP-Adresse ist erforderlich.');
      return;
    }
    final port = int.tryParse(_portCtrl.text.trim()) ?? _protocol.defaultPort;
    if (port < 1 || port > 65535) {
      setState(() => _error = 'Port muss zwischen 1 und 65535 liegen.');
      return;
    }

    final tags = _tagsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.saveHost(
        id: widget.existing?.id,
        payload: <String, dynamic>{
          'name': _nameCtrl.text.trim().isEmpty ? hostname : _nameCtrl.text.trim(),
          'hostname': hostname,
          'port': port,
          'protocol': _protocol.value,
          'username': _usernameCtrl.text.trim(),
          'groupId': _groupId,
          'credentialId': _credentialId,
          'tags': tags,
          'notes': _notesCtrl.text.trim(),
        },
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
    final groups = widget.controller.groups;
    final creds = widget.controller.credentials;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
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
                          'Verbindungsdetails festlegen und mit einem Vault-Zugang verknüpfen.',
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
              const SizedBox(height: 18),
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
                    hintText: 'z.B. root@192.168.1.50:22 oder vnc://mac-mini.local',
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text('Protokoll', style: neoSectionEyebrowStyle(p)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: HostProtocol.values.map((proto) {
                  final selected = _protocol == proto;
                  return ChoiceChip(
                    selected: selected,
                    label: Text(proto.label),
                    onSelected: (_) {
                      setState(() {
                        final prevDefault = _protocol.defaultPort.toString();
                        _protocol = proto;
                        if (_portCtrl.text.trim().isEmpty ||
                            _portCtrl.text.trim() == prevDefault) {
                          _portCtrl.text = proto.defaultPort.toString();
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Anzeigename',
                        hintText: 'z.B. Proxmox Primary',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _usernameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Benutzername',
                        hintText: 'root',
                      ),
                    ),
                  ),
                ],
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
                        labelText: 'Hostname / IP',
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
                      initialValue: creds.any((c) => c.id == _credentialId)
                          ? _credentialId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Vault-Zugang (Credential)',
                      ),
                      items: <DropdownMenuItem<String?>>[
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Kein Zugang ausgewählt'),
                        ),
                        ...creds.map(
                          (c) => DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text('${c.name} (${c.kind.label})'),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => _credentialId = v),
                    ),
                  ),
                  const SizedBox(width: 12),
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
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tagsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tags (kommagetrennt)',
                  hintText: 'prod, homelab, debian',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notizen (optional)',
                  hintText: 'Standort, Zweck oder Wartungshinweise',
                ),
              ),
              if (_testResult != null) ...<Widget>[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: (_testResult!.reachable ? p.success : p.danger)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(NeoRadius.control),
                    border: Border.all(
                      color: (_testResult!.reachable ? p.success : p.danger)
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
                        color: _testResult!.reachable ? p.success : p.danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _testResult!.reachable
                              ? 'Erreichbar (${_testResult!.latencyMs} ms)'
                              : (_testResult!.error ?? 'Nicht erreichbar'),
                          style: TextStyle(
                            fontSize: 13,
                            color: _testResult!.reachable ? p.success : p.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: p.danger, fontSize: 13)),
              ],
              const SizedBox(height: 22),
              Row(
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
            ],
          ),
        ),
      ),
    );
  }
}
