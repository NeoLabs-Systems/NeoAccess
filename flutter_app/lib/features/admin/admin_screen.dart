import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

enum _AdminTab { users, server }

class _AdminSearchEntry {
  const _AdminSearchEntry(this.title, this.tab, this.keywords);

  final String title;
  final _AdminTab tab;
  final String keywords;

  bool matches(String query) {
    final haystack = '${title.toLowerCase()} $keywords';
    return query
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .every(haystack.contains);
  }
}

/// Server administration matching NeoRouter & NeoAgent 1:1:
/// clean title + description, search bar indexing all settings,
/// flat NeoLabs tab chips, and NeoSettingsGroup/NeoSettingsRow cards.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final TextEditingController _search = TextEditingController();
  _AdminTab _tab = _AdminTab.users;
  bool _loading = true;
  String? _error;

  List<AccessUser> _users = const [];
  Map<String, dynamic> _overview = const {};

  static const List<_AdminSearchEntry> _entries = <_AdminSearchEntry>[
    _AdminSearchEntry(
      'Registrierung',
      _AdminTab.users,
      'registration open signup registrierung offen',
    ),
    _AdminSearchEntry(
      'Benutzer',
      _AdminTab.users,
      'users accounts konten admin role 2fa delete disable',
    ),
    _AdminSearchEntry(
      'Letzte Aktivität',
      _AdminTab.users,
      'audit log connections ssh vnc history',
    ),
    _AdminSearchEntry(
      'Server-Informationen',
      _AdminTab.server,
      'version status resources encryption secretbox',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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

  void _openTab(_AdminTab tab) {
    setState(() {
      _tab = tab;
      _search.clear();
    });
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
                    decoration: const InputDecoration(
                      labelText: 'E-Mail (optional)',
                    ),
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
    final query = _search.text.trim().toLowerCase();
    final matches = query.isEmpty
        ? const <_AdminSearchEntry>[]
        : _entries.where((e) => e.matches(query)).toList();

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 940),
        child: ListView(
          padding: neoSettingsPagePadding(context),
          children: <Widget>[
            Text('Admin', style: neoDisplayTitleStyle(p, 30)),
            const SizedBox(height: 6),
            Text(
              'Benutzerkonten, Registrierungs-Richtlinien und Server-Status dieser Instanz.',
              style: TextStyle(fontSize: 14, color: p.textSecondary, height: 1.45),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (matches.isNotEmpty) _openTab(matches.first.tab);
              },
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Admin-Einstellungen durchsuchen...',
                prefixIcon: Icon(Icons.search, size: 18, color: p.textMuted),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.close, size: 18, color: p.textMuted),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            if (query.isNotEmpty)
              matches.isEmpty
                  ? NeoAccessEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Keine Treffer',
                      description: 'Keine Admin-Einstellung passt zu „$query“.',
                    )
                  : NeoSettingsCard(
                      palette: p,
                      children: <Widget>[
                        for (final entry in matches)
                          ListTile(
                            leading: Icon(
                              entry.tab == _AdminTab.users
                                  ? Icons.group_outlined
                                  : Icons.dns_outlined,
                              color: p.accent,
                            ),
                            title: Text(entry.title),
                            subtitle: Text(
                              entry.tab == _AdminTab.users
                                  ? 'Benutzer'
                                  : 'Server',
                              style: TextStyle(color: p.textMuted, fontSize: 12),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _openTab(entry.tab),
                          ),
                      ],
                    )
            else ...<Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _AdminTabChip(
                    icon: Icons.group_outlined,
                    label: 'Benutzer',
                    active: _tab == _AdminTab.users,
                    onTap: () => _openTab(_AdminTab.users),
                  ),
                  _AdminTabChip(
                    icon: Icons.dns_outlined,
                    label: 'Server',
                    active: _tab == _AdminTab.server,
                    onTap: () => _openTab(_AdminTab.server),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(_error!, style: TextStyle(color: p.danger))
              else if (_tab == _AdminTab.users)
                _buildUsersTab(p)
              else
                _buildServerTab(p),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUsersTab(NeoLabsPalette p) {
    final currentId = widget.controller.user?.id;
    final allowReg = _overview['allowRegistration'] == true;
    final logs = ((_overview['auditLogs'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: 'Registrierung',
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: 'Offene Registrierung',
              description:
                  'Erlaubt neuen Benutzern, sich selbstständig auf diesem Server zu registrieren.',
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
          title: 'Benutzer',
          description: '${_users.length} ${_users.length == 1 ? "Konto" : "Konten"}',
          trailing: FilledButton.icon(
            onPressed: _createUserDialog,
            icon: const Icon(Icons.person_add_outlined, size: 17),
            label: const Text('Benutzer erstellen'),
          ),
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
                        'Du',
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
                            child: Text(
                              u.isAdmin ? 'Admin entziehen' : 'Zum Admin',
                            ),
                          ),
                          const SizedBox(width: 6),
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
        ),
        NeoSettingsGroup(
          palette: p,
          title: 'Letzte Aktivität',
          description: 'Verbindungs- und Sicherheitsereignisse dieser Instanz.',
          children: <Widget>[
            if (logs.isEmpty)
              NeoSettingsRow(
                palette: p,
                label: 'Keine Ereignisse protokolliert',
              )
            else
              for (final entry in logs.take(15))
                NeoSettingsRow(
                  palette: p,
                  label: '${entry['action']} · ${entry['details']}',
                  description:
                      '${entry['username'] ?? '-'} · ${entry['remoteAddr'] ?? ''} · ${entry['createdAt'] ?? ''}',
                ),
          ],
        ),
      ],
    );
  }

  Widget _buildServerTab(NeoLabsPalette p) {
    return NeoSettingsGroup(
      palette: p,
      title: 'Server',
      description: 'Laufzeitdaten und Sicherheitskonfiguration von NeoAccess.',
      children: <Widget>[
        NeoSettingsRow(
          palette: p,
          label: 'Version',
          description: '${_overview['version'] ?? '-'}',
        ),
        NeoSettingsRow(
          palette: p,
          label: 'Ressourcen',
          description:
              '${_overview['userCount'] ?? 0} Benutzer · ${_overview['hostCount'] ?? 0} Server · ${_overview['snippetCount'] ?? 0} Snippets',
        ),
        NeoSettingsRow(
          palette: p,
          label: 'Verschlüsselung',
          description:
              'AES-256-GCM (neolabs-go/secretbox) für Host-Zugänge & 2FA-Secrets.',
        ),
      ],
    );
  }
}

class _AdminTabChip extends StatelessWidget {
  const _AdminTabChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final radius = BorderRadius.circular(NeoRadius.control);
    return Material(
      color: active ? p.accentMuted : p.bgCard,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: active ? p.accent.withValues(alpha: 0.45) : p.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 16,
                color: active ? p.accent : p.textMuted,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? p.textPrimary : p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
