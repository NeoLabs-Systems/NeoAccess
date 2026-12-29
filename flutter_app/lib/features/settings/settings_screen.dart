import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';

const double _railBreakpoint = 760;
const double _railWidth = 268;

enum _SettingsPage { account, security, appearance, system }

enum _SettingsScope { account, app }

extension on _SettingsPage {
  _SettingsScope get scope =>
      (this == _SettingsPage.account || this == _SettingsPage.security)
      ? _SettingsScope.account
      : _SettingsScope.app;

  IconData get icon => switch (this) {
    _SettingsPage.account => Icons.person_outline,
    _SettingsPage.security => Icons.shield_outlined,
    _SettingsPage.appearance => Icons.palette_outlined,
    _SettingsPage.system => Icons.dns_outlined,
  };

  String get label => switch (this) {
    _SettingsPage.account => 'Account',
    _SettingsPage.security => 'Sicherheit',
    _SettingsPage.appearance => 'Erscheinungsbild',
    _SettingsPage.system => 'System',
  };

  String get description => switch (this) {
    _SettingsPage.account =>
      'Dein angemeldetes Profil und die aktive Sitzung auf diesem Server.',
    _SettingsPage.security =>
      'Zwei-Faktor-Authentifizierung (TOTP) zum Schutz deiner Server-Zugänge.',
    _SettingsPage.appearance =>
      'Farbschema für die NeoLabs Control Surface (Paper / Deep Olive).',
    _SettingsPage.system =>
      'Server-Version, gespeicherte Hosts und Sicherheitsstatus.',
  };
}

extension on _SettingsScope {
  String get label => switch (this) {
    _SettingsScope.account => 'Account',
    _SettingsScope.app => 'App',
  };
}

/// 1:1 NeoLabs Settings screen built directly on NeoSettingsLayout,
/// NeoSettingsNav, NeoSettingsGroup and NeoSettingsRow from neolabs_flutter.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _search = TextEditingController();
  _SettingsPage? _selected;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_SettingsPage> _filteredPages() {
    final q = _search.text.trim().toLowerCase();
    return _SettingsPage.values
        .where(
          (page) =>
              q.isEmpty ||
              '${page.label} ${page.description}'.toLowerCase().contains(q),
        )
        .toList();
  }

  void _open(_SettingsPage page) {
    setState(() {
      _selected = page;
      _search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final pages = _filteredPages();

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < _railBreakpoint;
        final shown = _selected ?? _SettingsPage.account;

        final sections = <NeoSettingsNavSection>[
          for (final scope in _SettingsScope.values)
            NeoSettingsNavSection(
              label: scope.label,
              items: <NeoSettingsNavItem>[
                for (final page in pages.where((e) => e.scope == scope))
                  NeoSettingsNavItem(
                    id: page.name,
                    label: page.label,
                    icon: page.icon,
                    subtitle: page.description,
                  ),
              ],
            ),
        ];

        return NeoSettingsLayout(
          palette: p,
          breakpoint: _railBreakpoint,
          railWidth: _railWidth,
          showNavigationOnCompact: _selected == null,
          navigation: NeoSettingsNav(
            palette: p,
            title: 'Einstellungen',
            sections: sections,
            selectedId: compact ? null : shown.name,
            compact: compact,
            searchController: _search,
            searchHint: 'Einstellungen durchsuchen',
            onSearchChanged: (_) => setState(() {}),
            emptyLabel: 'Keine passenden Einstellungen gefunden.',
            onSelect: (id) {
              final next = _SettingsPage.values.firstWhere(
                (e) => e.name == id,
                orElse: () => _SettingsPage.account,
              );
              _open(next);
            },
          ),
          content: _SettingsPageContent(
            key: ValueKey<_SettingsPage>(shown),
            controller: widget.controller,
            page: shown,
            onBack: compact ? () => setState(() => _selected = null) : null,
          ),
        );
      },
    );
  }
}

class _SettingsPageContent extends StatelessWidget {
  const _SettingsPageContent({
    super.key,
    required this.controller,
    required this.page,
    this.onBack,
  });

  final NeoAccessController controller;
  final _SettingsPage page;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final compact = MediaQuery.sizeOf(context).width < _railBreakpoint;

    return ListView(
      padding: neoSettingsPagePadding(context),
      children: <Widget>[
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (onBack != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onBack,
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 16,
                      ),
                      label: const Text('Einstellungen'),
                    ),
                  ),
                Text(
                  page.scope.label.toUpperCase(),
                  style: TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.7,
                    color: p.accentHover,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  page.label,
                  style: neoDisplayTitleStyle(p, compact ? 24 : 30),
                ),
                const SizedBox(height: 6),
                Text(
                  page.description,
                  style: TextStyle(
                    fontSize: 14,
                    color: p.textSecondary,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 26),
                switch (page) {
                  _SettingsPage.account => _AccountSection(controller: controller),
                  _SettingsPage.security => _SecuritySection(controller: controller),
                  _SettingsPage.appearance => _AppearanceSection(controller: controller),
                  _SettingsPage.system => _SystemSection(controller: controller),
                },
                const SizedBox(height: NeoSpacing.xl),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountSection extends StatelessWidget {
  const _AccountSection({required this.controller});

  final NeoAccessController controller;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final user = controller.user;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: 'Profil',
          description: 'Informationen zu deinem lokalen NeoAccess-Benutzerkonto.',
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: 'Benutzername',
              description: user?.username ?? '-',
              tag: user?.isAdmin == true ? 'Admin' : null,
            ),
            NeoSettingsRow(
              palette: p,
              label: 'E-Mail',
              description: (user?.email.isNotEmpty == true)
                  ? user!.email
                  : 'Keine E-Mail-Adresse hinterlegt',
              blurDescription: user?.email.isNotEmpty == true,
            ),
          ],
        ),
        NeoSettingsGroup(
          palette: p,
          title: 'Sitzung',
          description: 'Beende deine aktuelle Anmeldung auf diesem Gerät.',
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: 'Abmelden',
              description:
                  'Schließt alle offenen Konsolen-Sessions und löscht das Sitzungs-Cookie.',
              control: OutlinedButton.icon(
                onPressed: () => controller.logout(),
                icon: const Icon(Icons.logout_rounded, size: 16),
                label: const Text('Abmelden'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SecuritySection extends StatefulWidget {
  const _SecuritySection({required this.controller});

  final NeoAccessController controller;

  @override
  State<_SecuritySection> createState() => _SecuritySectionState();
}

class _SecuritySectionState extends State<_SecuritySection> {
  String? _pendingSecret;
  String? _pendingUri;
  final _codeCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _startSetup() async {
    setState(() => _busy = true);
    try {
      final data = await widget.controller.api.setup2FA();
      if (mounted) {
        setState(() {
          _pendingSecret = data['secret'] as String?;
          _pendingUri = data['otpauthUri'] as String?;
        });
      }
    } catch (e) {
      if (mounted) showNeoToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmEnable() async {
    setState(() => _busy = true);
    try {
      final updated = await widget.controller.api.enable2FA(_codeCtrl.text.trim());
      widget.controller.setCurrentUser(updated);
      if (mounted) {
        setState(() {
          _pendingSecret = null;
          _pendingUri = null;
          _codeCtrl.clear();
        });
        showNeoToast(context, 'Zwei-Faktor-Authentifizierung aktiviert.');
      }
    } catch (e) {
      if (mounted) showNeoToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableDialog() async {
    final passCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('2FA deaktivieren'),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Passwort zur Bestätigung',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Deaktivieren'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final updated = await widget.controller.api.disable2FA(passCtrl.text);
        widget.controller.setCurrentUser(updated);
        if (mounted) showNeoToast(context, '2FA deaktiviert.');
      } catch (e) {
        if (mounted) showNeoToast(context, e.toString(), isError: true);
      }
    }
    passCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final enabled = widget.controller.user?.totpEnabled == true;

    return NeoSettingsGroup(
      palette: p,
      title: 'Zwei-Faktor-Authentifizierung (TOTP)',
      description:
          'Nutze eine Authenticator-App (z.B. 1Password, Apple Passwords, Ente Auth) für zusätzlichen Schutz.',
      children: <Widget>[
        NeoSettingsRow(
          palette: p,
          label: 'Authenticator-App',
          tag: enabled ? 'Aktiv' : 'Inaktiv',
          description: enabled
              ? 'Bei jeder Anmeldung wird ein 6-stelliger Einmalcode abgefragt.'
              : 'Richte TOTP ein, um deine Server-Verbindungen mit 2FA abzusichern.',
          control: enabled
              ? OutlinedButton(
                  onPressed: _disableDialog,
                  child: const Text('Deaktivieren'),
                )
              : FilledButton(
                  onPressed: _busy ? null : _startSetup,
                  child: const Text('2FA einrichten'),
                ),
        ),
        if (_pendingUri != null && _pendingSecret != null)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    NeoAuthQrPlate(
                      payload: _pendingUri!,
                      preparing: false,
                      size: 164,
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '1. QR-Code scannen',
                            style: neoSectionTitleStyle(p),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Scanne den Code mit deiner Authenticator-App oder kopiere den Schlüssel manuell:',
                            style: TextStyle(fontSize: 13, color: p.textSecondary),
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(text: _pendingSecret!),
                              );
                              showNeoToast(context, '2FA-Schlüssel kopiert.');
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: p.bgTertiary,
                                borderRadius: BorderRadius.circular(
                                  NeoRadius.control,
                                ),
                                border: Border.all(color: p.border),
                              ),
                              child: Text(
                                _pendingSecret!,
                                style: TextStyle(
                                  fontFamily: kNeoFontMono,
                                  package: kNeoFontPackage,
                                  fontSize: 12,
                                  color: p.accent,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: <Widget>[
                              SizedBox(
                                width: 170,
                                child: TextField(
                                  controller: _codeCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: '6-stelliger Code',
                                    hintText: '123456',
                                  ),
                                  onSubmitted: (_) => _confirmEnable(),
                                ),
                              ),
                              const SizedBox(width: 10),
                              FilledButton(
                                onPressed: _busy ? null : _confirmEnable,
                                child: const Text('Aktivieren'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection({required this.controller});

  final NeoAccessController controller;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return NeoSettingsGroup(
      palette: p,
      title: 'Farbschema',
      description:
          'Wähle zwischen hellem Paper-Theme, dunklem Deep-Olive-Theme oder der Systemeinstellung.',
      children: <Widget>[
        NeoSettingsRow(
          palette: p,
          label: 'Theme-Modus',
          description: 'Gilt sofort für alle Tabs und das Terminal-Interface.',
          control: ListenableBuilder(
            listenable: controller.themeController,
            builder: (context, _) => SegmentedButton<ThemeMode>(
              segments: const <ButtonSegment<ThemeMode>>[
                ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ButtonSegment(value: ThemeMode.light, label: Text('Hell')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dunkel')),
              ],
              selected: <ThemeMode>{controller.themeController.mode},
              onSelectionChanged: (s) =>
                  controller.themeController.setMode(s.first),
            ),
          ),
        ),
      ],
    );
  }
}

class _SystemSection extends StatelessWidget {
  const _SystemSection({required this.controller});

  final NeoAccessController controller;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return NeoSettingsGroup(
      palette: p,
      title: 'NeoAccess Server',
      description: 'Status der laufenden Instanz und gespeicherter Daten.',
      children: <Widget>[
        NeoSettingsRow(
          palette: p,
          label: 'Version',
          description: controller.serverVersion,
        ),
        NeoSettingsRow(
          palette: p,
          label: 'Gespeicherte Ressourcen',
          description:
              '${controller.hosts.length} Server · ${controller.groups.length} Gruppen · ${controller.snippets.length} Snippets',
        ),
        NeoSettingsRow(
          palette: p,
          label: 'Verschlüsselung',
          description:
              'Alle Zugangsdaten und 2FA-Secrets werden mit AES-256-GCM (neolabs-go/secretbox) verschlüsselt gespeichert.',
        ),
      ],
    );
  }
}
