import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import '../assistant/admin_ai_tab.dart';
import 'admin_update.dart';

enum _AdminTab { users, providers, server }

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

/// Server administration matching NeoRouter & NeoAgent 1:1.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final TextEditingController _search = TextEditingController();
  late final NeoUpdateController _updates = createNeoAccessUpdateController(
    widget.controller.api,
  );
  _AdminTab _tab = _AdminTab.users;
  bool _loading = true;
  String? _error;

  List<AccessUser> _users = const [];
  Map<String, dynamic> _overview = const {};

  @override
  void initState() {
    super.initState();
    final saved = widget.controller.adminTab == 'ai'
        ? 'providers'
        : widget.controller.adminTab;
    for (final tab in _AdminTab.values) {
      if (tab.name == saved) {
        _tab = tab;
        break;
      }
    }
    _load();
    _updates.load();
  }

  @override
  void dispose() {
    _updates.dispose();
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
    widget.controller.setAdminTab(tab.name);
    setState(() {
      _tab = tab;
      _search.clear();
    });
  }

  Future<void> _createUserDialog() async {
    final t = AppL10n.of(context);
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
            title: Text(t.adminAddUser),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: userCtrl,
                    autofocus: true,
                    decoration: InputDecoration(labelText: t.authUsername),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    decoration: InputDecoration(labelText: t.authEmailOptional),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: InputDecoration(labelText: t.authPassword),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t.adminToggleAdmin),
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
                child: Text(t.commonCancel),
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
                child: Text(t.commonCreate),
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
      if (mounted) showNeoToast(context, t.commonCreate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final entries = <_AdminSearchEntry>[
      _AdminSearchEntry(
        t.adminAllowRegistration,
        _AdminTab.users,
        'registration open signup registrierung',
      ),
      _AdminSearchEntry(
        t.adminNavUsers,
        _AdminTab.users,
        'users accounts konten admin role 2fa delete disable',
      ),
      _AdminSearchEntry(
        t.adminNavAudit,
        _AdminTab.users,
        'audit log connections ssh vnc history',
      ),
      _AdminSearchEntry(
        t.adminTabProviders,
        _AdminTab.providers,
        'providers anbieter ai ki assistant neorouter model llm router',
      ),
      _AdminSearchEntry(
        t.adminNavSettings,
        _AdminTab.server,
        'version status resources server update channel release',
      ),
    ];

    final query = _search.text.trim().toLowerCase();
    final matches = query.isEmpty
        ? const <_AdminSearchEntry>[]
        : entries.where((e) => e.matches(query)).toList();

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 940),
        child: ListView(
          padding: neoSettingsPagePadding(context),
          children: <Widget>[
            Text(t.navAdmin, style: neoDisplayTitleStyle(p, 30)),
            const SizedBox(height: 6),
            Text(
              t.adminSubtitle,
              style: TextStyle(fontSize: 14, color: p.textSecondary, height: 1.45),
            ),
            const SizedBox(height: 16),
            NeoUpdateBanner(
              palette: p,
              controller: _updates,
              strings: neoAccessUpdateStrings(t),
              onReload: _load,
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (matches.isNotEmpty) _openTab(matches.first.tab);
              },
              decoration: InputDecoration(
                isDense: true,
                hintText: t.settingsSearchHint,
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
                      title: t.paletteEmpty,
                      description: query,
                    )
                  : NeoSettingsCard(
                      palette: p,
                      children: <Widget>[
                        for (final entry in matches)
                          ListTile(
                            leading: Icon(
                              switch (entry.tab) {
                                _AdminTab.users => Icons.group_outlined,
                                _AdminTab.providers => Icons.key_outlined,
                                _AdminTab.server => Icons.dns_outlined,
                              },
                              color: p.accent,
                            ),
                            title: Text(entry.title),
                            subtitle: Text(
                              switch (entry.tab) {
                                _AdminTab.users => t.adminNavUsers,
                                _AdminTab.providers => t.adminTabProviders,
                                _AdminTab.server => t.adminNavSettings,
                              },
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
                    label: t.adminNavUsers,
                    active: _tab == _AdminTab.users,
                    onTap: () => _openTab(_AdminTab.users),
                  ),
                  _AdminTabChip(
                    icon: Icons.key_outlined,
                    label: t.adminTabProviders,
                    active: _tab == _AdminTab.providers,
                    onTap: () => _openTab(_AdminTab.providers),
                  ),
                  _AdminTabChip(
                    icon: Icons.dns_outlined,
                    label: t.adminNavSettings,
                    active: _tab == _AdminTab.server,
                    onTap: () => _openTab(_AdminTab.server),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (_tab == _AdminTab.providers)
                AdminAiTab(controller: widget.controller)
              else if (_loading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(_error!, style: TextStyle(color: p.danger))
              else if (_tab == _AdminTab.users)
                _buildUsersTab(p, t)
              else
                _buildServerTab(p, t),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUsersTab(NeoLabsPalette p, AppL10n t) {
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
          title: t.adminAllowRegistration,
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.adminAllowRegistration,
              description: t.adminAllowRegistrationDesc,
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
          title: t.adminNavUsers,
          description: '${_users.length}',
          trailing: FilledButton.icon(
            onPressed: _createUserDialog,
            icon: const Icon(Icons.person_add_outlined, size: 17),
            label: Text(t.adminAddUser),
          ),
          children: <Widget>[
            for (final u in _users)
              NeoSettingsRow(
                palette: p,
                label: u.username,
                tag: u.isAdmin
                    ? t.adminRoleAdmin
                    : (u.disabled ? t.commonDisabled : null),
                description: [
                  if (u.email.isNotEmpty) u.email,
                  '2FA: ${u.totpEnabled ? t.commonEnabled : t.commonDisabled}',
                ].join(' · '),
                blurDescription: u.email.isNotEmpty,
                control: u.id == currentId
                    ? Text(
                        '—',
                        style: TextStyle(fontSize: 12.5, color: p.textMuted),
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          OutlinedButton(
                            onPressed: () async {
                              await widget.controller.api.updateAdminUser(u.id, {
                                'isAdmin': !u.isAdmin,
                              });
                              await _load();
                            },
                            child: Text(
                              u.isAdmin ? t.adminRoleUser : t.adminMakeAdmin,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Reset password',
                            onPressed: () async {
                              try {
                                final temp = await widget.controller.api
                                    .adminResetPassword(u.id);
                                if (!mounted) return;
                                await showDialog<void>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text('Temporary password · ${u.username}'),
                                    content: SizedBox(
                                      width: 400,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: <Widget>[
                                          Text(
                                            'Share this one-time password securely. The user will be required to choose a new password on next sign-in.',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: p.bgTertiary,
                                              borderRadius: BorderRadius.circular(
                                                NeoRadius.control,
                                              ),
                                              border: Border.all(color: p.border),
                                            ),
                                            child: SelectableText(
                                              temp,
                                              style: TextStyle(
                                                fontFamily: kNeoFontMono,
                                                package: kNeoFontPackage,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    actions: <Widget>[
                                      FilledButton(
                                        onPressed: () => Navigator.of(ctx).pop(),
                                        child: const Text('Done'),
                                      ),
                                    ],
                                  ),
                                );
                              } catch (e) {
                                if (mounted) {
                                  showNeoToast(
                                    context,
                                    e is NeoApiException ? e.message : '$e',
                                    isError: true,
                                  );
                                }
                              }
                            },
                            icon: const Icon(Icons.key_outlined, size: 18),
                          ),
                          IconButton(
                            tooltip: u.disabled
                                ? t.adminToggleEnable
                                : t.adminToggleDisable,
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
                            tooltip: t.adminDeleteUser,
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: Text(t.adminDeleteUser),
                                  content: Text(
                                    t.hostsDeleteConfirmBody(u.username),
                                  ),
                                  actions: <Widget>[
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(false),
                                      child: Text(t.commonCancel),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(true),
                                      child: Text(t.commonDelete),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                try {
                                  await widget.controller.api.deleteAdminUser(
                                    u.id,
                                  );
                                  await _load();
                                } catch (e) {
                                  if (mounted) {
                                    showNeoToast(
                                      context,
                                      e.toString(),
                                      isError: true,
                                    );
                                  }
                                }
                              }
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
          title: t.adminNavAudit,
          children: <Widget>[
            if (logs.isEmpty)
              NeoSettingsRow(
                palette: p,
                label: t.adminAuditEmpty,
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

  Widget _buildServerTab(NeoLabsPalette p, AppL10n t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: t.settingsSystemServer,
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.adminMetricVersion,
              description: '${_overview['version'] ?? '-'}',
            ),
            NeoSettingsRow(
              palette: p,
              label: t.adminMetricUsers,
              description: '${_overview['userCount'] ?? 0}',
            ),
            NeoSettingsRow(
              palette: p,
              label: t.adminMetricServers,
              description: '${_overview['hostCount'] ?? 0}',
            ),
          ],
        ),
        NeoUpdateSettings(
          palette: p,
          controller: _updates,
          strings: neoAccessUpdateStrings(t),
        ),
      ],
    );
  }
}

/// Pill-shaped tab chip matching NeoAgent & NeoRouter admin console 1:1.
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
    final radius = BorderRadius.circular(NeoRadius.pill);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: radius,
            color: active ? p.bgTertiary : Colors.transparent,
            border: Border.all(
              color: active ? p.borderLight : p.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 15,
                color: active ? p.textPrimary : p.textMuted,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontFamily: kNeoFontSans,
                  package: kNeoFontPackage,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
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
