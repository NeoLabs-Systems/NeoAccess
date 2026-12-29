import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import '../assistant/ai_settings_page.dart';
import '../oauth/connected_apps_page.dart';
import 'account_export_helper.dart';
import 'passkeys_section.dart';
import 'qr_scanner_dialog.dart';

const double _railBreakpoint = 760;
const double _railWidth = 268;

enum _SettingsPage { profile, security, connectedApps, general, ai }

enum _SettingsScope { account, app }

extension on _SettingsPage {
  _SettingsScope get scope =>
      (this == _SettingsPage.profile ||
          this == _SettingsPage.security ||
          this == _SettingsPage.connectedApps)
      ? _SettingsScope.account
      : _SettingsScope.app;

  IconData get icon => switch (this) {
    _SettingsPage.profile => Icons.person_outline,
    _SettingsPage.security => Icons.shield_outlined,
    _SettingsPage.connectedApps => Icons.key_outlined,
    _SettingsPage.general => Icons.tune,
    _SettingsPage.ai => Icons.auto_awesome_outlined,
  };

  String label(AppL10n t) => switch (this) {
    _SettingsPage.profile => t.settingsPageProfile,
    _SettingsPage.security => t.settingsPageSecurity,
    _SettingsPage.connectedApps => t.settingsPageConnectedApps,
    _SettingsPage.general => t.settingsPageGeneral,
    _SettingsPage.ai => t.settingsPageAi,
  };

  String description(AppL10n t) => switch (this) {
    _SettingsPage.profile => t.settingsPageProfileDescription,
    _SettingsPage.security => t.settingsPageSecurityDescription,
    _SettingsPage.connectedApps => t.settingsPageConnectedAppsDesc,
    _SettingsPage.general => t.settingsPageGeneralDescription,
    _SettingsPage.ai => t.settingsPageAiDesc,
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
  void initState() {
    super.initState();
    final saved = widget.controller.settingsPage;
    for (final p in _SettingsPage.values) {
      if (p.name == saved && _isPageVisible(p)) {
        _selected = p;
        break;
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _isPageVisible(_SettingsPage page) {
    if (page == _SettingsPage.ai) {
      return widget.controller.aiServerEnabled ||
          widget.controller.user?.isAdmin == true;
    }
    return true;
  }

  List<_SettingsPage> _filteredPages(AppL10n t) {
    final q = _search.text.trim().toLowerCase();
    return _SettingsPage.values
        .where(_isPageVisible)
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
    if (!_isPageVisible(page)) return;
    widget.controller.setSettingsPage(page.name);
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
        final selected = _selected != null && _isPageVisible(_selected!)
            ? _selected
            : null;
        final shown = selected ?? _SettingsPage.profile;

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
          showNavigationOnCompact: selected == null,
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
                  _SettingsPage.connectedApps => ConnectedAppsPage(controller: controller),
                  _SettingsPage.general => _GeneralSection(controller: controller),
                  _SettingsPage.ai => AiSettingsPage(controller: controller),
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

class _ProfileSection extends StatefulWidget {
  const _ProfileSection({required this.controller});

  final NeoAccessController controller;

  @override
  State<_ProfileSection> createState() => _ProfileSectionState();
}

class _ProfileSectionState extends State<_ProfileSection> {
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _emailCtrl;
  final _emailPasswordCtrl = TextEditingController();
  final _emailCodeCtrl = TextEditingController();

  bool _savingName = false;
  String? _nameError;
  bool _savingEmail = false;
  String? _emailError;
  String? _emailSuccess;

  @override
  void initState() {
    super.initState();
    final user = widget.controller.user;
    _displayNameCtrl = TextEditingController(text: user?.displayName ?? '');
    _emailCtrl = TextEditingController(text: user?.email ?? '');
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _emailCtrl.dispose();
    _emailPasswordCtrl.dispose();
    _emailCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveDisplayName() async {
    final t = AppL10n.of(context);
    setState(() {
      _savingName = true;
      _nameError = null;
    });
    try {
      final updated = await widget.controller.api.updateDisplayName(
        _displayNameCtrl.text.trim(),
      );
      widget.controller.setCurrentUser(updated);
      if (mounted) {
        showNeoToast(context, t.settingsDisplayNameSaved);
      }
    } catch (e) {
      if (mounted) setState(() => _nameError = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _saveEmail() async {
    final t = AppL10n.of(context);
    setState(() {
      _savingEmail = true;
      _emailError = null;
      _emailSuccess = null;
    });
    try {
      final updated = await widget.controller.api.updateEmail(
        email: _emailCtrl.text.trim(),
        currentPassword: _emailPasswordCtrl.text,
        code: _emailCodeCtrl.text.trim(),
      );
      widget.controller.setCurrentUser(updated);
      if (mounted) {
        setState(() {
          _emailPasswordCtrl.clear();
          _emailCodeCtrl.clear();
          _emailSuccess = t.settingsEmailSaved;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _emailError = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _savingEmail = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final user = widget.controller.user;
    final username = user?.username ?? '-';
    final currentEmail = (user?.email.isNotEmpty == true)
        ? user!.email
        : t.settingsEmailNotSet;
    final twoFactor = user?.totpEnabled == true;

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
              label: t.settingsDisplayName,
              description: _nameError ?? t.settingsDisplayNameDesc,
              fillControl: true,
              control: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _displayNameCtrl,
                      maxLength: 64,
                      decoration: InputDecoration(
                        labelText: t.settingsDisplayName,
                        counterText: '',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _savingName ? null : _saveDisplayName(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _savingName ? null : _saveDisplayName,
                    child: _savingName
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(t.commonSave),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    t.authEmail,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: NeoSensitiveBlur(
                      enabled: user?.email.isNotEmpty == true,
                      child: Text(
                        t.settingsEmailCurrent(currentEmail),
                        style: TextStyle(fontSize: 13, color: p.textSecondary),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  NeoSensitiveBlur.field(
                    enabled: _emailCtrl.text.trim().isNotEmpty,
                    child: TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: t.authEmail),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailPasswordCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: t.settingsCurrentPassword,
                      helperText: t.settingsEmailPasswordHelp,
                    ),
                  ),
                  if (twoFactor) ...<Widget>[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _emailCodeCtrl,
                      autofillHints: const <String>[AutofillHints.oneTimeCode],
                      decoration: InputDecoration(
                        labelText: t.settings2faOrRecoveryCode,
                      ),
                    ),
                  ],
                  if (_emailError != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      _emailError!,
                      style: TextStyle(color: p.danger, fontSize: 13),
                    ),
                  ],
                  if (_emailSuccess != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      _emailSuccess!,
                      style: TextStyle(color: p.success, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      onPressed: _savingEmail ? null : _saveEmail,
                      child: _savingEmail
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(t.settingsSaveEmail),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        NeoAccountDataGroup(
          palette: p,
          api: widget.controller.api.accountApi,
          texts: NeoAccountDataTexts(
            title: t.settingsYourData,
            exportLabel: t.settingsExportMyData,
            exportDescription: t.settingsExportDesc,
            exportButton: t.settingsExportButton,
            exportTitle: t.settingsExportMyData,
            deleteLabel: t.settingsDeleteAccount,
            deleteDescription: t.settingsDeleteAccountDesc,
            deleteButton: t.settingsDeleteAccount,
            deleteTitle: t.settingsDeleteAccountTitle,
            deleteMessage: t.settingsDeleteAccountMessage,
            passwordLabel: t.settingsCurrentPassword,
            codeLabel: t.settings2faOrRecoveryCode,
            confirmLabel: t.settingsTypeToConfirm,
            cancel: t.commonCancel,
          ),
          username: username,
          hasPassword: true,
          twoFactor: twoFactor,
          deleteBlocked: user?.isAdmin == true
              ? t.settingsDeleteAdminBlocked
              : null,
          save: saveAccountExport,
          onExported: (_) {
            if (mounted) showNeoToast(context, t.settingsExportedToast);
          },
          onDeleted: () => widget.controller.logout(),
          describeError: _friendlyError,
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
                onPressed: () => widget.controller.logout(),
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
  final _currentPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _setupPasswordCtrl = TextEditingController();
  final _disablePasswordCtrl = TextEditingController();
  final _disableCodeCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  bool _changingPassword = false;
  String? _passwordError;
  String? _passwordSuccess;
  bool _busy = false;

  late final NeoSessionsController _sessions = NeoSessionsController.api(
    widget.controller.api.accountApi,
  );

  @override
  void dispose() {
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _setupPasswordCtrl.dispose();
    _disablePasswordCtrl.dispose();
    _disableCodeCtrl.dispose();
    _codeCtrl.dispose();
    _sessions.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    final t = AppL10n.of(context);
    final next = _newPasswordCtrl.text;
    final confirm = _confirmPasswordCtrl.text;
    if (next.length < 8) {
      setState(() {
        _passwordError = t.settingsPasswordTooShort;
        _passwordSuccess = null;
      });
      return;
    }
    if (next != confirm) {
      setState(() {
        _passwordError = t.settingsPasswordMismatch;
        _passwordSuccess = null;
      });
      return;
    }
    setState(() {
      _changingPassword = true;
      _passwordError = null;
      _passwordSuccess = null;
    });
    try {
      await widget.controller.api.changePassword(
        currentPassword: _currentPasswordCtrl.text,
        newPassword: next,
      );
      if (mounted) {
        setState(() {
          _currentPasswordCtrl.clear();
          _newPasswordCtrl.clear();
          _confirmPasswordCtrl.clear();
          _passwordSuccess = t.settingsPasswordChanged;
        });
        _sessions.load();
      }
    } catch (e) {
      if (mounted) setState(() => _passwordError = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _changingPassword = false);
    }
  }

  Future<void> _startSetup() async {
    setState(() => _busy = true);
    try {
      final data = await widget.controller.api.setup2FA(
        _setupPasswordCtrl.text,
      );
      if (mounted) {
        setState(() {
          _pendingSecret = data['secret'] as String?;
          _pendingUri = data['otpauthUri'] as String?;
        });
      }
    } catch (e) {
      if (mounted) showNeoToast(context, _friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmEnable() async {
    final t = AppL10n.of(context);
    setState(() => _busy = true);
    try {
      final updated = await widget.controller.api.enable2FA(
        _codeCtrl.text.trim(),
      );
      widget.controller.setCurrentUser(updated);
      if (mounted) {
        setState(() {
          _pendingSecret = null;
          _pendingUri = null;
          _setupPasswordCtrl.clear();
          _codeCtrl.clear();
        });
        showNeoToast(context, t.settings2faEnabledSuccess);
      }
    } catch (e) {
      if (mounted) showNeoToast(context, _friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableTwoFactor() async {
    final t = AppL10n.of(context);
    setState(() => _busy = true);
    try {
      final updated = await widget.controller.api.disable2FA(
        _disablePasswordCtrl.text,
        code: _disableCodeCtrl.text.trim(),
      );
      widget.controller.setCurrentUser(updated);
      if (mounted) {
        _disablePasswordCtrl.clear();
        _disableCodeCtrl.clear();
        showNeoToast(context, t.settings2faDisabledSuccess);
      }
    } catch (e) {
      if (mounted) showNeoToast(context, _friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final user = widget.controller.user;
    final enabled = user?.totpEnabled == true;
    final showQrScanner =
        MediaQuery.sizeOf(context).width < NeoBreakpoints.mobile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showQrScanner)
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
          title: t.settingsPasswordSection,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(20),
              child: _buildPasswordPanel(p, t, user?.username ?? '', user?.email ?? ''),
            ),
          ],
        ),
        PasskeysSection(controller: widget.controller),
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
            Padding(
              padding: const EdgeInsets.all(20),
              child: enabled
                  ? _buildDisableTwoFactorPanel(p, t)
                  : _buildEnableTwoFactorPanel(p, t),
            ),
          ],
        ),
        NeoSessionsGroup(
          palette: p,
          controller: _sessions,
          texts: NeoSessionsTexts(
            title: t.settingsActiveSessions,
            description: t.settingsActiveSessionsDesc,
            currentTag: t.settingsThisDevice,
            revoke: t.settingsSessionRevoke,
            signOutEverywhere: t.settingsSessionSignOutAll,
            empty: t.settingsSessionEmpty,
          ),
          label: _describeSessionDevice,
          description: (s) => _describeSessionDetails(t, s),
          describeError: _friendlyError,
        ),
      ],
    );
  }

  Widget _buildPasswordPanel(
    NeoLabsPalette p,
    AppL10n t,
    String username,
    String email,
  ) {
    final next = _newPasswordCtrl.text;
    final score = _scorePassword(next);
    final barColor = next.isEmpty
        ? p.borderLight
        : score < 3
        ? p.danger
        : p.success;
    final barValue = next.isEmpty ? 0.0 : (score / 4.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _currentPasswordCtrl,
          obscureText: true,
          decoration: InputDecoration(labelText: t.settingsCurrentPassword),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _newPasswordCtrl,
          obscureText: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: t.settingsNewPassword),
        ),
        if (next.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: barValue,
              backgroundColor: p.borderLight,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _confirmPasswordCtrl,
          obscureText: true,
          decoration: InputDecoration(labelText: t.settingsConfirmNewPassword),
          onSubmitted: (_) => _changingPassword ? null : _changePassword(),
        ),
        if (_passwordError != null) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            _passwordError!,
            style: TextStyle(color: p.danger, fontSize: 13),
          ),
        ],
        if (_passwordSuccess != null) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            _passwordSuccess!,
            style: TextStyle(color: p.success, fontSize: 13),
          ),
        ],
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _changingPassword ? null : _changePassword,
            child: _changingPassword
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(t.settingsChangePassword),
          ),
        ),
      ],
    );
  }

  Widget _buildEnableTwoFactorPanel(NeoLabsPalette p, AppL10n t) {
    if (_pendingUri == null || _pendingSecret == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _setupPasswordCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: t.settingsCurrentPassword,
            ),
            onSubmitted: (_) => _busy ? null : _startSetup(),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _startSetup,
            icon: const Icon(Icons.qr_code_2_outlined, size: 18),
            label: Text(t.settings2faStartSetup),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          t.settings2faScanHint,
          style: TextStyle(fontSize: 13, color: p.textSecondary),
        ),
        const SizedBox(height: 14),
        Center(
          child: NeoAuthQrPlate(
            payload: _pendingUri!,
            preparing: false,
            size: 200,
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: _pendingSecret!));
              showNeoToast(context, t.commonCopied);
            },
            borderRadius: BorderRadius.circular(NeoRadius.control),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: p.bgTertiary,
                borderRadius: BorderRadius.circular(NeoRadius.control),
                border: Border.all(color: p.border),
              ),
              child: SelectableText(
                _pendingSecret!,
                style: TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 12.5,
                  color: p.textSecondary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _codeCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: t.settings2faCodeLabel,
            hintText: '123456',
          ),
          onSubmitted: (_) => _busy ? null : _confirmEnable(),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            FilledButton.icon(
              onPressed: _busy ? null : _confirmEnable,
              icon: const Icon(Icons.verified_user_outlined, size: 18),
              label: Text(t.settings2faConfirmEnable),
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
    );
  }

  Widget _buildDisableTwoFactorPanel(NeoLabsPalette p, AppL10n t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextField(
          controller: _disablePasswordCtrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: t.settingsCurrentPassword,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _disableCodeCtrl,
          autofillHints: const <String>[AutofillHints.oneTimeCode],
          decoration: InputDecoration(
            labelText: t.settings2faOrRecoveryCode,
          ),
          onSubmitted: (_) => _busy ? null : _disableTwoFactor(),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _disableTwoFactor,
          icon: const Icon(Icons.lock_open_outlined, size: 18),
          label: Text(t.settings2faDisableButton),
        ),
      ],
    );
  }
}

String _friendlyError(Object error) {
  if (error is NeoApiException) return error.message;
  return error.toString();
}

int _scorePassword(String password) {
  if (password.isEmpty) return 0;
  var score = 1;
  if (password.length >= 8) score++;
  if (password.length >= 12) score++;
  final hasUpper = RegExp(r'[A-Z]').hasMatch(password);
  final hasLower = RegExp(r'[a-z]').hasMatch(password);
  final hasDigitOrSymbol = RegExp(r'[^A-Za-z]').hasMatch(password);
  if (hasUpper && hasLower && hasDigitOrSymbol && password.length >= 8) score++;
  return score.clamp(1, 4);
}

String _describeSessionDevice(NeoAccountSession s) {
  final ua = (s.userAgent ?? '').toLowerCase();
  String browser = 'Browser';
  if (ua.contains('edg/')) {
    browser = 'Edge';
  } else if (ua.contains('chrome/') && !ua.contains('chromium')) {
    browser = 'Chrome';
  } else if (ua.contains('firefox/')) {
    browser = 'Firefox';
  } else if (ua.contains('safari/') && !ua.contains('chrome')) {
    browser = 'Safari';
  } else if (ua.contains('dart/')) {
    browser = 'NeoAccess App';
  }

  String os = '';
  if (ua.contains('mac os x') || ua.contains('macintosh')) {
    os = 'macOS';
  } else if (ua.contains('windows')) {
    os = 'Windows';
  } else if (ua.contains('android')) {
    os = 'Android';
  } else if (ua.contains('iphone') || ua.contains('ipad')) {
    os = 'iOS';
  } else if (ua.contains('linux')) {
    os = 'Linux';
  }
  return os.isEmpty ? browser : '$browser · $os';
}

String _describeSessionDetails(AppL10n t, NeoAccountSession s) {
  final parts = <String>[];
  if (s.ipAddress != null && s.ipAddress!.isNotEmpty) {
    parts.add(s.ipAddress!);
  }
  final seen = s.lastSeenAt ?? s.createdAt;
  if (seen != null) {
    final diff = DateTime.now().toUtc().difference(seen.toUtc());
    final ago = diff.inSeconds < 45
        ? t.timeJustNow
        : diff.inMinutes < 60
        ? t.timeMinutesAgo(diff.inMinutes)
        : diff.inHours < 24
        ? t.timeHoursAgo(diff.inHours)
        : t.timeDaysAgo(diff.inDays);
    parts.add(t.settingsSessionLastSeen(ago));
  }
  return parts.join(' · ');
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(NeoRadius.pill),
        gradient: LinearGradient(
          colors: <Color>[
            color.withValues(alpha: 0.18),
            color.withValues(alpha: 0.07),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.withValues(alpha: 0.26)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
        ],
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
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.settingsAppearance,
              tag: t.settingsThisDevice,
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
