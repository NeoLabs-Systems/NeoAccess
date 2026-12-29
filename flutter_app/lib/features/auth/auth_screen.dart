import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import 'qr_signin_panel.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  bool _registerMode = false;
  bool _requiresTotp = false;
  bool _obscurePassword = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _registerMode = widget.controller.needsSetup;
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _totpCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = AppL10n.of(context);
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = t.authUsernamePasswordRequired);
      return;
    }
    if (_requiresTotp && _totpCtrl.text.trim().isEmpty) {
      setState(() => _error = t.authTotpRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_registerMode) {
        await widget.controller.register(
          username: username,
          email: _emailCtrl.text.trim(),
          password: password,
        );
      } else {
        final needs2FA = await widget.controller.login(
          username,
          password,
          totpCode: _requiresTotp ? _totpCtrl.text.trim() : null,
        );
        if (needs2FA && mounted) {
          setState(() => _requiresTotp = true);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final compact = MediaQuery.sizeOf(context).width < NeoBreakpoints.mobile;
    final needsSetup = widget.controller.needsSetup;
    final showQr = !needsSetup && !_registerMode && !_requiresTotp;

    return NeoAuthPage(
      palette: p,
      compact: compact,
      children: <Widget>[
        NeoAuthCard(
          palette: p,
          compact: compact,
          mark: const NeoAccessBrandMark(size: 52),
          markSize: 52,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              NeoAuthHeading(
                palette: p,
                title: needsSetup
                    ? t.authSetupTitle
                    : (_requiresTotp
                          ? t.authTotpCode
                          : (_registerMode
                                ? t.authCreateAccount
                                : t.authSignInTitle)),
                subtitle: needsSetup
                    ? t.authSetupSubtitle
                    : (_requiresTotp ? t.authTotpHint : t.appSubtitle),
              ),
              const SizedBox(height: 20),
              if (showQr) ...<Widget>[
                QrSignInPanel(controller: widget.controller),
                const SizedBox(height: 18),
                NeoOrDivider(palette: p, label: t.commonOr),
                const SizedBox(height: 18),
              ],
              if (_error != null) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(NeoRadius.control),
                    border: Border.all(color: p.danger.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: p.danger, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (!_requiresTotp) ...<Widget>[
                NeoLabeledField(
                  palette: p,
                  label: _registerMode ? t.authUsername : t.authUsernameOrEmail,
                  field: TextField(
                    controller: _usernameCtrl,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    decoration: neoAuthInputDecoration(p),
                  ),
                ),
                if (_registerMode) ...<Widget>[
                  const SizedBox(height: 14),
                  NeoLabeledField(
                    palette: p,
                    label: t.authEmailOptional,
                    field: TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: neoAuthInputDecoration(p),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                NeoLabeledField(
                  palette: p,
                  label: t.authPassword,
                  field: TextField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    decoration: neoAuthInputDecoration(
                      p,
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ] else ...<Widget>[
                NeoLabeledField(
                  palette: p,
                  label: t.authTotpCode,
                  field: TextField(
                    controller: _totpCtrl,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 18,
                      letterSpacing: 4,
                    ),
                    onSubmitted: (_) => _submit(),
                    decoration: neoAuthInputDecoration(p),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.onAccent,
                        ),
                      )
                    : Text(
                        needsSetup
                            ? t.authCreateAdminAccount
                            : (_requiresTotp
                                  ? t.authSignIn
                                  : (_registerMode
                                        ? t.authSubmitCreate
                                        : t.authSubmitSignIn)),
                      ),
              ),
              if (_requiresTotp) ...<Widget>[
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => setState(() {
                    _requiresTotp = false;
                    _totpCtrl.clear();
                    _error = null;
                  }),
                  child: Text(t.commonBack),
                ),
              ] else if (!needsSetup && widget.controller.allowRegistration) ...<Widget>[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _registerMode = !_registerMode;
                          _error = null;
                        }),
                  child: Text(
                    _registerMode
                        ? t.authSwitchToSignIn
                        : t.authSwitchToRegister,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
