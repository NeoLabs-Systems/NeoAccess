import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import 'qr_scanner_dialog.dart';

const double _railBreakpoint = 760;
const double _railWidth = 268;

enum _SettingsPage { profile, security, general }

enum _SettingsScope { account, app }

extension on _SettingsPage {
  _SettingsScope get scope =>
      (this == _SettingsPage.profile || this == _SettingsPage.security)
      ? _SettingsScope.account
      : _SettingsScope.app;

  IconData get icon => switch (this) {
    _SettingsPage.profile => Icons.person_outline,
    _SettingsPage.security => Icons.shield_outlined,
    _SettingsPage.general => Icons.tune,
  };

  String label(AppL10n t) => switch (this) {
    _SettingsPage.profile => t.settingsPageProfile,
    _SettingsPage.security => t.settingsPageSecurity,
    _SettingsPage.general => t.settingsPageGeneral,
  };

  String description(AppL10n t) => switch (this) {
    _SettingsPage.profile => t.settingsPageProfileDescription,
    _SettingsPage.security => t.settingsPageSecurityDescription,
    _SettingsPage.general => t.settingsPageGeneralDescription,
  };
}

extension on _SettingsScope {
  String label(AppL10n t) => switch (this) {
    _SettingsScope.account => t.settingsScopeAccount,
    _SettingsScope.app => t.settingsScopeApp,
  };
}

/// 1:1 NeoLabs Settings screen aligned with NeoAgent's structure and wording:
/// Account (Profile, Sign-in & security) + App (General).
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

  List<_SettingsPage> _filteredPages(AppL10n t) {
    final q = _search.text.trim().toLowerCase();
    return _SettingsPage.values
        .where(
          (page) =>
              q.isEmpty ||
              '${page.label(t)} ${page.description(t)}'
                  .toLowerCase()
                  .contains(q),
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
    final t = AppL10n.of(context);
    final pages = _filteredPages(t);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < _railBreakpoint;
        final shown = _selected ?? _SettingsPage.profile;

        final sections = <NeoSettingsNavSection>[
          for (final scope in _SettingsScope.values)
            NeoSettingsNavSection(
              label: scope.label(t),
              items: <NeoSettingsNavItem>[
                for (final page in pages.where((e) => e.scope == scope))
                  NeoSettingsNavItem(
                    id: page.name,
                    label: page.label(t),
                    icon: page.icon,
                    subtitle: page.description(t),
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
            title: t.navSettings,
            sections: sections,
            selectedId: compact ? null : shown.name,
            compact: compact,
            searchController: _search,
            searchHint: t.settingsSearchHint,
            onSearchChanged: (_) => setState(() {}),
            emptyLabel: t.paletteEmpty,
            onSelect: (id) {
              final next = _SettingsPage.values.firstWhere(
                (e) => e.name == id,
                orElse: () => _SettingsPage.profile,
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
    final t = AppL10n.of(context);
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
                      label: Text(t.navSettings),
                    ),
                  ),
                Text(
                  page.scope.label(t).toUpperCase(),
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
                  page.label(t),
                  style: neoDisplayTitleStyle(p, compact ? 24 : 30),
                ),
                const SizedBox(height: 6),
                Text(
                  page.description(t),
                  style: TextStyle(
                    fontSize: 14,
                    color: p.textSecondary,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 26),
                switch (page) {
                  _SettingsPage.profile => _ProfileSection(controller: controller),
                  _SettingsPage.security => _SecuritySection(controller: controller),
                  _SettingsPage.general => _GeneralSection(controller: controller),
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

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.controller});

  final NeoAccessController controller;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final user = controller.user;
    final username = user?.username ?? '-';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: t.settingsPageProfile,
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.authUsername,
              description: t.settingsUsernameDesc,
              control: Text(
                '@$username',
                style: TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 13.5,
                  color: p.textPrimary,
                ),
              ),
            ),
            NeoSettingsRow(
              palette: p,
              label: t.authEmail,
              description: (user?.email.isNotEmpty == true)
                  ? user!.email
                  : '—',
              blurDescription: user?.email.isNotEmpty == true,
            ),
          ],
        ),
        NeoSettingsGroup(
          palette: p,
          title: t.settingsThisDevice,
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.authSignOut,
              description: t.settingsProfileSignOutDesc,
              control: OutlinedButton.icon(
                onPressed: () => controller.logout(),
                icon: const Icon(Icons.logout_rounded, size: 17),
                label: Text(t.authSignOut),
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
    final t = AppL10n.of(context);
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
        showNeoToast(context, t.settings2faEnabledSuccess);
      }
    } catch (e) {
      if (mounted) showNeoToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableDialog() async {
    final t = AppL10n.of(context);
    final passCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.settings2faDisableButton),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(
            labelText: t.settings2faDisablePasswordLabel,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.settings2faDisableButton),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final updated = await widget.controller.api.disable2FA(passCtrl.text);
        widget.controller.setCurrentUser(updated);
        if (mounted) showNeoToast(context, t.settings2faDisabledSuccess);
      } catch (e) {
        if (mounted) showNeoToast(context, e.toString(), isError: true);
      }
    }
    passCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final enabled = widget.controller.user?.totpEnabled == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: t.settingsQrTitle,
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.settingsScanLoginQr,
              description: t.settingsScanLoginQrDesc,
              control: FilledButton.icon(
                onPressed: () => startQrLoginApprovalFlow(
                  context,
                  widget.controller,
                ),
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                label: Text(t.settingsScanLoginQr),
              ),
            ),
          ],
        ),
        NeoSettingsGroup(
          palette: p,
          title: t.settings2faTitle,
          description: enabled
              ? t.settings2faEnabledDesc
              : t.settings2faDisabledDesc,
          trailing: _StatusPill(
            label: enabled ? t.commonEnabled : t.commonDisabled,
            color: enabled ? p.success : p.warning,
          ),
          children: <Widget>[
            if (_pendingUri != null && _pendingSecret != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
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
                            t.settings2faScanHint,
                            style: TextStyle(fontSize: 13, color: p.textSecondary),
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(text: _pendingSecret!),
                              );
                              showNeoToast(context, t.commonCopied);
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
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              SizedBox(
                                width: 190,
                                child: TextField(
                                  controller: _codeCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: t.settings2faCodeLabel,
                                    hintText: '123456',
                                  ),
                                  onSubmitted: (_) => _confirmEnable(),
                                ),
                              ),
                              FilledButton(
                                onPressed: _busy ? null : _confirmEnable,
                                child: Text(t.settings2faConfirmEnable),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => setState(() {
                                        _pendingSecret = null;
                                        _pendingUri = null;
                                        _codeCtrl.clear();
                                      }),
                                child: Text(t.commonCancel),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: enabled
                      ? OutlinedButton(
                          onPressed: _disableDialog,
                          child: Text(t.settings2faDisableButton),
                        )
                      : FilledButton(
                          onPressed: _busy ? null : _startSetup,
                          child: Text(t.settings2faEnableButton),
                        ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(NeoRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _GeneralSection extends StatelessWidget {
  const _GeneralSection({required this.controller});

  final NeoAccessController controller;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final currentLang = controller.locale?.languageCode ?? 'system';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: t.settingsAppearance,
          description: t.settingsAppearanceDesc,
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.settingsAppearance,
              description: t.settingsAppearanceDesc,
              control: ListenableBuilder(
                listenable: controller.themeController,
                builder: (context, _) => SegmentedButton<ThemeMode>(
                  segments: <ButtonSegment<ThemeMode>>[
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text(t.settingsThemeSystem),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text(t.settingsThemeLight),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text(t.settingsThemeDark),
                    ),
                  ],
                  selected: <ThemeMode>{controller.themeController.mode},
                  onSelectionChanged: (s) =>
                      controller.themeController.setMode(s.first),
                ),
              ),
            ),
            if (controller.festiveController.isSeasonActive)
              NeoFestiveSettingsRow(
                palette: p,
                controller: controller.festiveController,
                label: t.settingsFestiveTitle,
                description: t.settingsFestiveDesc,
              ),
          ],
        ),
        NeoSettingsGroup(
          palette: p,
          title: t.settingsLanguage,
          description: t.settingsLanguageDesc,
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.settingsLanguage,
              description: t.settingsLanguageDesc,
              control: SegmentedButton<String>(
                segments: <ButtonSegment<String>>[
                  ButtonSegment(
                    value: 'system',
                    label: Text(t.settingsLanguageSystem),
                  ),
                  ButtonSegment(
                    value: 'en',
                    label: Text(t.settingsLanguageEnglish),
                  ),
                  ButtonSegment(
                    value: 'de',
                    label: Text(t.settingsLanguageGerman),
                  ),
                ],
                selected: <String>{currentLang},
                onSelectionChanged: (s) {
                  final v = s.first;
                  controller.setLocale(v == 'system' ? null : Locale(v));
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
