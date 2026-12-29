import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../l10n/gen/app_localizations.dart';

class _QrChallenge {
  _QrChallenge(Map<String, dynamic> json)
    : id = json['challengeId'] as String,
      pollToken = json['pollToken'] as String,
      payload = json['qrPayload'] as String,
      expiresAt = DateTime.tryParse(json['expiresAt'] as String? ?? '');

  final String id;
  final String pollToken;
  final String payload;
  final DateTime? expiresAt;

  int get secondsLeft {
    final exp = expiresAt;
    if (exp == null) return 0;
    final left = exp.difference(DateTime.now().toUtc()).inSeconds;
    return left < 0 ? 0 : left;
  }
}

/// NeoLabs QR-code sign-in panel backed by `neolabs-go/qrlogin` and
/// `neolabs_flutter`'s `NeoQrSignInCard` + `NeoQrPolling`.
class QrSignInPanel extends StatefulWidget {
  const QrSignInPanel({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<QrSignInPanel> createState() => _QrSignInPanelState();
}

class _QrSignInPanelState extends State<QrSignInPanel> {
  _QrChallenge? _challenge;
  bool _preparing = false;
  bool _longPoll = false;
  bool _declined = false;
  String? _scannedBy;
  String? _error;

  late final NeoQrPolling _polling = NeoQrPolling(
    poll: _poll,
    serverHoldsPolls: () => _longPoll,
    canPoll: () => mounted && _challenge != null,
  );
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onShow: () {
      _foreground = true;
      _applyVisibility();
    },
    onHide: () {
      _foreground = false;
      _polling.pause();
    },
  );
  late final Timer _countdown;
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);
  ModalRoute<Object?>? _codeRoute;
  bool _inline = false;
  bool _dialogOpen = false;
  bool _foreground = true;

  bool get _onScreen => (_inline || _dialogOpen) && _foreground;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _revision.value++;
  }

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _challenge != null) setState(() {});
    });
  }

  @override
  void dispose() {
    final route = _codeRoute;
    if (route != null && route.isActive) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => route.navigator?.removeRoute(route),
      );
    }
    _countdown.cancel();
    _lifecycle.dispose();
    _polling.dispose();
    _revision.dispose();
    super.dispose();
  }

  void _applyVisibility() {
    if (!mounted) return;
    if (!_onScreen) {
      _polling.pause();
    } else if (_challenge != null) {
      _polling.start();
    } else if (!_preparing && !_declined && _error == null) {
      unawaited(_prepare());
    }
  }

  void _setInline(bool inline) {
    if (_inline == inline) return;
    _inline = inline;
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyVisibility());
  }

  Future<void> _openCode() async {
    _dialogOpen = true;
    _applyVisibility();
    final t = AppL10n.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        _codeRoute = ModalRoute.of(dialogContext);
        return AlertDialog(
          title: Text(t.qrSignIn),
          content: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(t.qrSignInHint),
                const SizedBox(height: NeoSpacing.md),
                ValueListenableBuilder<int>(
                  valueListenable: _revision,
                  builder: (_, _, _) => NeoAuthQrPlate(
                    size: 240,
                    payload: _challenge?.payload,
                    preparing: _preparing,
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(t.commonCancel),
            ),
          ],
        );
      },
    );
    _codeRoute = null;
    _dialogOpen = false;
    _applyVisibility();
  }

  Future<void> _prepare() async {
    if (!mounted) return;
    _polling.pause();
    setState(() {
      _preparing = true;
      _challenge = null;
      _scannedBy = null;
      _error = null;
      _declined = false;
    });
    try {
      final result = await widget.controller.api.createQrChallenge();
      if (!mounted) return;
      setState(() => _challenge = _QrChallenge(result));
      if (_onScreen) _polling.start(fresh: true);
    } catch (error) {
      if (mounted) setState(() => _error = _describe(error));
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  String _describe(Object error) => error is NeoApiException
      ? error.message
      : AppL10n.of(context).commonServerUnreachable;

  Future<bool?> _poll() async {
    final challenge = _challenge;
    if (challenge == null) return null;
    try {
      final status = await widget.controller.api.qrChallengeStatus(
        challenge.id,
        challenge.pollToken,
        knownStatus: _scannedBy == null ? 'pending' : 'scanned',
      );
      if (!mounted || _challenge != challenge) return null;
      _longPoll = status['longPoll'] == true;
      if (_error != null) setState(() => _error = null);
      switch (status['status']) {
        case 'approved':
          await _claim(challenge);
          return null;
        case 'scanned':
          final scanner = status['scannedBy'] as Map?;
          setState(() => _scannedBy = scanner?['label'] as String? ?? '');
        case 'declined':
          _polling.pause();
          setState(() {
            _challenge = null;
            _declined = true;
          });
          return null;
        case 'expired' || 'claimed':
          unawaited(_prepare());
          return null;
      }
      return true;
    } catch (error) {
      if (!mounted || _challenge != challenge) return null;
      setState(() => _error = _describe(error));
      return false;
    }
  }

  Future<void> _claim(_QrChallenge challenge) async {
    _polling.pause();
    setState(() => _challenge = null);
    final signedIn = await widget.controller.claimQrLogin(
      challenge.id,
      challenge.pollToken,
    );
    if (!signedIn && mounted) await _prepare();
  }

  Future<void> _cancelScan() async {
    final challenge = _challenge;
    _polling.pause();
    if (challenge != null) {
      try {
        await widget.controller.api.qrChallengeCancel(
          challenge.id,
          challenge.pollToken,
        );
      } catch (_) {}
    }
    if (mounted) await _prepare();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final hintStyle = TextStyle(color: p.textSecondary, fontSize: 13, height: 1.45);
    final scannedBy = _scannedBy;
    if (scannedBy != null) {
      return Column(
        children: <Widget>[
          Text(
            t.qrSignInScanned(scannedBy.isEmpty ? t.commonUnknown : scannedBy),
            textAlign: TextAlign.center,
            style: hintStyle,
          ),
          TextButton(onPressed: _cancelScan, child: Text(t.commonCancel)),
        ],
      );
    }

    final challenge = _challenge;
    final seconds = challenge?.secondsLeft ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoQrSignInCard(
          palette: p,
          payload: challenge?.payload,
          preparing: _preparing,
          title: t.qrSignIn,
          instructions: t.qrSignInHint,
          status: seconds > 0
              ? t.qrRefreshesIn('$seconds')
              : t.qrWaitingForCode,
          refreshLabel: t.qrSignInNewCode,
          openLabel: t.qrShowCode,
          onRefresh: () => unawaited(_prepare()),
          onOpen: () => unawaited(_openCode()),
          onLayout: _setInline,
        ),
        if (_declined) ...<Widget>[
          const SizedBox(height: NeoSpacing.sm),
          Text(t.qrSignInDeclined, textAlign: TextAlign.center, style: hintStyle),
        ],
        if (_error != null) ...<Widget>[
          const SizedBox(height: NeoSpacing.sm),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.danger, fontSize: 12.5),
          ),
        ],
      ],
    );
  }
}
