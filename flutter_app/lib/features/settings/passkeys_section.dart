import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

/// Passkeys (WebAuthn) management group for Settings › Sign-in & security,
/// matching NeoAgent / NeoCloud's Passkeys section.
class PasskeysSection extends StatefulWidget {
  const PasskeysSection({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<PasskeysSection> createState() => _PasskeysSectionState();
}

class _PasskeysSectionState extends State<PasskeysSection> {
  final _webAuthn = createNeoWebAuthnClient();
  List<PasskeyItem> _items = const <PasskeyItem>[];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.controller.api.listPasskeys();
      if (mounted) setState(() => _items = list);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is NeoApiException ? e.message : '$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addPasskey() async {
    final labelCtrl = TextEditingController();
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add passkey'),
        content: TextField(
          controller: labelCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Passkey name',
            hintText: 'MacBook Touch ID, YubiKey…',
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(labelCtrl.text.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    labelCtrl.dispose();
    if (label == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final options = await widget.controller.api.beginPasskeyRegister();
      final attestation = await _webAuthn.createCredential(options);
      final updated = await widget.controller.api.finishPasskeyRegister(
        attestation,
        label: label.isEmpty ? 'Passkey' : label,
      );
      if (mounted) {
        setState(() => _items = updated);
        showNeoToast(context, 'Passkey added');
      }
    } on NeoWebAuthnException catch (e) {
      if (!e.cancelled && mounted) {
        showNeoToast(context, e.message, isError: true);
      }
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename(PasskeyItem item) async {
    final ctrl = TextEditingController(text: item.label);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename passkey'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Passkey name'),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (next == null || next.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.controller.api.renamePasskey(item.id, next);
      if (mounted) setState(() => _items = updated);
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(PasskeyItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove "${item.label}"?'),
        content: const Text(
          'This passkey will no longer be able to sign in to your account.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.controller.api.deletePasskey(item.id);
      if (mounted) {
        setState(() => _items = updated);
        showNeoToast(context, 'Passkey removed');
      }
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return NeoSettingsGroup(
      palette: p,
      title: 'Passkeys',
      description:
          'Sign in with Touch ID, Face ID, Windows Hello, or a hardware security key.',
      trailing: _webAuthn.isSupported
          ? OutlinedButton.icon(
              onPressed: _busy ? null : _addPasskey,
              icon: const Icon(Icons.fingerprint_rounded, size: 17),
              label: const Text('Add passkey'),
            )
          : null,
      children: <Widget>[
        if (_loading)
          NeoSettingsRow(
            palette: p,
            label: 'Loading passkeys…',
            control: const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (_error != null)
          NeoSettingsRow(
            palette: p,
            label: 'Could not load passkeys',
            description: _error,
            control: TextButton(onPressed: _load, child: const Text('Retry')),
          )
        else if (_items.isEmpty)
          NeoSettingsRow(
            palette: p,
            label: 'No passkeys registered',
            description: _webAuthn.isSupported
                ? 'Add a passkey for faster, phishing-resistant sign-in.'
                : 'Passkeys are supported in modern web browsers.',
          )
        else
          for (final item in _items)
            NeoSettingsRow(
              palette: p,
              label: item.label.isEmpty ? 'Passkey' : item.label,
              tag: item.backedUp ? 'SYNCED' : null,
              description: item.lastUsedAt != null
                  ? 'Domain: ${item.rpId} · Last used ${item.lastUsedAt}'
                  : 'Domain: ${item.rpId}',
              control: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    tooltip: 'Rename',
                    onPressed: _busy ? null : () => _rename(item),
                    icon: const Icon(Icons.edit_outlined, size: 17),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: _busy ? null : () => _remove(item),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 17,
                      color: p.danger,
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
