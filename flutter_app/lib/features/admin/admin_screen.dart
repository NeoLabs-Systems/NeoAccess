import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

enum _AdminTab { users, server, audit }

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  _AdminTab _tab = _AdminTab.users;
  bool _loading = true;
  String? _error;

  List<AccessUser> _users = const [];
  Map<String, dynamic> _overview = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        widget.controller.api.listAdminUsers(),
        widget.controller.api.fetchAdminOverview(),
      ]);
      if (mounted) {
        setState(() {
          _users = results[0] as List<AccessUser>;
          _overview = results[1] as Map<String, dynamic>;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createUserDialog() async {
    final userCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var isAdmin = false;
    String? err;
    var saving = false;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final p = paletteOf(ctx);
          return AlertDialog(
            title: const Text('Benutzer erstellen'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: userCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Benutzername'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: 'E-Mail (optional)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Initiales Passwort (min. 8 Zeichen)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Administrator-Rechte'),
                    value: isAdmin,
                    onChanged: (v) => setLocal(() => isAdmin = v),
                  ),
                  if (err != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(err!, style: TextStyle(color: p.danger, fontSize: 13)),
                  ],
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
                child: const Text('Abbrechen'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        setLocal(() {
                          saving = true;
                          err = null;
                        });
                        try {
                          await widget.controller.api.createAdminUser(
                            username: userCtrl.text.trim(),
                            email: emailCtrl.text.trim(),
                            password: passCtrl.text,
                            isAdmin: isAdmin,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        } catch (e) {
                          setLocal(() {
                            saving = false;
                            err = e.toString();
                          });
                        }
                      },
                child: const Text('Erstellen'),
              ),
            ],
          );
        },
      ),
    );
    userCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
    if (created == true) {
      await _load();
      if (mounted) showNeoToast(context, 'Benutzer angelegt.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kNeoContentMaxWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 40),
          children: <Widget>[
            NeoAccessPageHeader(
              eyebrow: 'Server-Administration',
              title: 'Admin',
              subtitle:
                  'Benutzerverwaltung, Registrierungs-Richtlinien und Audit-Protokoll.',
              actions: <Widget>[
                IconButton.outlined(
                  tooltip: 'Aktualisieren',
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
                if (_tab == _AdminTab.users)
                  FilledButton.icon(
                    onPressed: _createUserDialog,
                    icon: const Icon(Icons.person_add_outlined, size: 17),
                    label: const Text('Benutzer erstellen'),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  avatar: const Icon(Icons.group_outlined, size: 16),
                  label: Text('Benutzer (${_users.length})'),
                  selected: _tab == _AdminTab.users,
                  onSelected: (_) => setState(() => _tab = _AdminTab.users),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.dns_outlined, size: 16),
                  label: const Text('Server'),
                  selected: _tab == _AdminTab.server,
                  onSelected: (_) => setState(() => _tab = _AdminTab.server),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.history_rounded, size: 16),
                  label: const Text('Audit-Log'),
                  selected: _tab == _AdminTab.audit,
                  onSelected: (_) => setState(() => _tab = _AdminTab.audit),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Text(_error!, style: TextStyle(color: p.danger))
            else if (_tab == _AdminTab.users)
              _buildUsersTab(p)
            else if (_tab == _AdminTab.server)
              _buildServerTab(p)
            else
              _buildAuditTab(p),
          ],
        ),
      ),
    );
  }

  Widget _buildUsersTab(NeoLabsPalette p) {
    final currentId = widget.controller.user?.id;
    return NeoSettingsGroup(
      palette: p,
      title: 'Benutzerkonten',
      description: 'Verwalte Zugänge, Admin-Rollen und 2FA-Status.',
      children: <Widget>[
        for (final u in _users)
          NeoSettingsRow(
            palette: p,
            label: u.username,
            tag: u.isAdmin ? 'Admin' : (u.disabled ? 'Deaktiviert' : null),
            description: [
              if (u.email.isNotEmpty) u.email,
              u.totpEnabled ? '2FA aktiv' : '2FA inaktiv',
            ].join(' · '),
            control: u.id == currentId
                ? Text(
                    'Aktuelles Konto',
                    style: TextStyle(fontSize: 12.5, color: p.textMuted),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      OutlinedButton(
                        onPressed: () async {
                          await widget.controller.api.updateAdminUser(u.id, {
                            'isAdmin': !u.isAdmin,
                          });
                          await _load();
                        },
                        child: Text(u.isAdmin ? 'Admin entziehen' : 'Zum Admin'),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: u.disabled ? 'Aktivieren' : 'Deaktivieren',
                        onPressed: () async {
                          await widget.controller.api.updateAdminUser(u.id, {
                            'disabled': !u.disabled,
                          });
                          await _load();
                        },
                        icon: Icon(
                          u.disabled
                              ? Icons.check_circle_outline_rounded
                              : Icons.block_rounded,
                          size: 18,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Benutzer löschen',
                        onPressed: () async {
                          await widget.controller.api.deleteAdminUser(u.id);
                          await _load();
                        },
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: p.danger,
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    );
  }

  Widget _buildServerTab(NeoLabsPalette p) {
    final allowReg = _overview['allowRegistration'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: 'Zugang & Registrierung',
          description: 'Steuere, ob sich neue Benutzer selbst registrieren dürfen.',
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: 'Offene Registrierung erlauben',
              description:
                  'Wenn deaktiviert, können nur Admins neue Konten erstellen.',
              control: Switch(
                value: allowReg,
                onChanged: (v) async {
                  await widget.controller.api.updateAdminSettings(
                    allowRegistration: v,
                  );
                  await _load();
                },
              ),
            ),
          ],
        ),
        NeoSettingsGroup(
          palette: p,
          title: 'Instanz-Übersicht',
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: 'Server-Version',
              description: '${_overview['version'] ?? '-'}',
            ),
            NeoSettingsRow(
              palette: p,
              label: 'Ressourcen',
              description:
                  '${_overview['userCount'] ?? 0} Benutzer · ${_overview['hostCount'] ?? 0} Server · ${_overview['snippetCount'] ?? 0} Snippets',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAuditTab(NeoLabsPalette p) {
    final logs = ((_overview['auditLogs'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    if (logs.isEmpty) {
      return const NeoAccessEmptyState(
        icon: Icons.history_rounded,
        title: 'Noch keine Audit-Einträge',
        description: 'SSH- und VNC-Verbindungen werden hier automatisch protokolliert.',
      );
    }
    return NeoSettingsGroup(
      palette: p,
      title: 'Letzte Verbindungen',
      children: <Widget>[
        for (final entry in logs)
          NeoSettingsRow(
            palette: p,
            label: '${entry['action']} · ${entry['details']}',
            description:
                '${entry['username'] ?? '-'} · ${entry['remoteAddr'] ?? ''} · ${entry['createdAt'] ?? ''}',
          ),
      ],
    );
  }
}
