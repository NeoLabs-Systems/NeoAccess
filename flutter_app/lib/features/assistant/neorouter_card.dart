import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import 'external_url.dart';

/// Shared NeoRouter connection card matching NeoCloud / NeoAgent's Admin &
/// Settings NeoRouter UI. Supports both OAuth 2.0 device flow sign-in and
/// direct URL + API key configuration.
class NeoRouterConnectCard extends StatefulWidget {
  const NeoRouterConnectCard({
    super.key,
    required this.controller,
    required this.scope,
    this.onChanged,
  });

  final NeoAccessController controller;
  final String scope; // 'server' or 'user'
  final VoidCallback? onChanged;

  @override
  State<NeoRouterConnectCard> createState() => _NeoRouterConnectCardState();
}

class _NeoRouterConnectCardState extends State<NeoRouterConnectCard> {
  Map<String, dynamic>? _state;
  String? _loadError;
  bool _busy = false;
  Map<String, dynamic>? _pending;
  int _attempt = 0;

  bool get _isServer => widget.scope == 'server';

  Map<String, dynamic> get _mine {
    final raw = _state?[_isServer ? 'server' : 'user'];
    return raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final state = await widget.controller.api.neoRouterState();
      if (!mounted) return;
      setState(() {
        _state = state;
        _loadError = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loadError = e is NeoApiException ? e.message : '$e');
      }
    }
  }

  void _openLink(String url) {
    if (!openExternalUrl(url)) {
      unawaited(Clipboard.setData(ClipboardData(text: url)));
      if (mounted) {
        showNeoToast(context, 'Approval link copied to clipboard');
      }
    }
  }

  Future<void> _connect() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _NeoRouterConnectDialog(
        controller: widget.controller,
        scope: widget.scope,
      ),
    );
    if (result == null || !mounted) return;

    // Direct API key mode finishes immediately.
    if (result['status'] == 'completed') {
      showNeoToast(context, 'NeoRouter connected');
      await _load();
      await widget.controller.refreshAiStatus();
      widget.onChanged?.call();
      return;
    }

    // OAuth 2.0 device flow: open verification link and poll status.
    final id = (result['id'] as String?) ?? '';
    final url = (result['url'] as String?) ?? '';
    if (url.isNotEmpty) {
      _openLink(url);
    }
    final attempt = ++_attempt;
    setState(() => _pending = result);
    try {
      while (mounted && attempt == _attempt) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!mounted || attempt != _attempt) return;
        final st = await widget.controller.api.neoRouterConnectStatus(id);
        final status = (st['status'] as String?) ?? '';
        if (status == 'completed') {
          if (!mounted) return;
          showNeoToast(context, 'NeoRouter connected');
          await _load();
          await widget.controller.refreshAiStatus();
          widget.onChanged?.call();
          return;
        }
        if (status == 'failed') {
          throw Exception((st['error'] as String?) ?? 'NeoRouter sign-in failed');
        }
      }
    } catch (e) {
      if (mounted && attempt == _attempt) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted && attempt == _attempt) {
        setState(() => _pending = null);
      }
    }
  }

  Future<void> _disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disconnect NeoRouter?'),
        content: Text(
          _isServer
              ? 'This disconnects the server-wide NeoRouter connection. Accounts without a personal NeoRouter will lose AI access.'
              : 'This disconnects your personal NeoRouter connection and falls back to the server default if available.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await widget.controller.api.disconnectNeoRouter(widget.scope);
      await _load();
      await widget.controller.refreshAiStatus();
      widget.onChanged?.call();
      if (mounted) showNeoToast(context, 'NeoRouter disconnected');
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
    final pending = _pending;

    Widget row;
    if (pending != null) {
      final code = (pending['userCode'] as String?) ?? '';
      final url = (pending['url'] as String?) ?? '';
      row = NeoSettingsRow(
        palette: p,
        label: 'NeoRouter',
        description: 'Waiting for approval in NeoRouter · Code: $code',
        control: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            if (url.isNotEmpty)
              TextButton(
                onPressed: () => _openLink(url),
                child: const Text('Open again'),
              ),
            TextButton(
              onPressed: () => setState(() {
                _attempt++;
                _pending = null;
              }),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
    } else if (_state == null) {
      row = NeoSettingsRow(
        palette: p,
        label: 'NeoRouter',
        description: _loadError ?? 'Checking NeoRouter connection…',
        control: _loadError == null
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : TextButton(
                onPressed: () => unawaited(_load()),
                child: const Text('Retry'),
              ),
      );
    } else {
      final mine = _mine;
      final connected = mine['connected'] == true;
      final serverRaw = _state?['server'];
      final serverConnected =
          serverRaw is Map<String, dynamic> && serverRaw['connected'] == true;

      if (!connected) {
        final desc = _isServer
            ? 'Connect your NeoRouter instance to provide AI models to all users.'
            : (serverConnected
                  ? 'Using the server NeoRouter by default. Connect your own to override.'
                  : 'Connect your personal NeoRouter instance to power the AI assistant.');
        row = NeoSettingsRow(
          palette: p,
          label: 'NeoRouter',
          description: desc,
          control: Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _StatusBadge(label: 'Not set up', color: p.textMuted),
              OutlinedButton(
                onPressed: _busy ? null : _connect,
                child: const Text('Connect'),
              ),
            ],
          ),
        );
      } else {
        final address = (mine['address'] as String?) ?? '';
        row = NeoSettingsRow(
          palette: p,
          label: 'NeoRouter',
          description: address.isNotEmpty ? address : 'Connected',
          blurDescription: address.isNotEmpty,
          control: Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _StatusBadge(label: 'Connected', color: p.success),
              OutlinedButton(
                onPressed: _busy ? null : _connect,
                child: const Text('Reconnect'),
              ),
              IconButton(
                tooltip: 'Disconnect',
                onPressed: _busy ? null : _disconnect,
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: p.danger),
              ),
            ],
          ),
        );
      }
    }

    return NeoSettingsGroup(
      palette: p,
      title: _isServer ? 'NeoRouter (Server)' : 'Personal NeoRouter',
      description: _isServer
          ? 'Routes AI assistant requests across your configured NeoRouter providers.'
          : 'Optional account-level NeoRouter connection.',
      children: <Widget>[row],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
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

class _NeoRouterConnectDialog extends StatefulWidget {
  const _NeoRouterConnectDialog({
    required this.controller,
    required this.scope,
  });

  final NeoAccessController controller;
  final String scope;

  @override
  State<_NeoRouterConnectDialog> createState() =>
      _NeoRouterConnectDialogState();
}

class _NeoRouterConnectDialogState extends State<_NeoRouterConnectDialog> {
  final _addressCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  bool _manualKey = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _addressCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final addr = _addressCtrl.text.trim();
    if (addr.isEmpty) {
      setState(() => _error = 'Enter your NeoRouter address.');
      return;
    }
    if (_manualKey && _apiKeyCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Enter a NeoRouter API key.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await widget.controller.api.connectNeoRouter(
        scope: widget.scope,
        address: addr,
        apiKey: _manualKey ? _apiKeyCtrl.text.trim() : null,
      );
      if (mounted) Navigator.of(context).pop(res);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is NeoApiException ? e.message : '$e',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return AlertDialog(
      title: const Text('Connect NeoRouter'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Enter the address of your NeoRouter instance to sign in with one click, or supply an API key directly.',
              style: TextStyle(fontSize: 13, color: p.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _addressCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'NeoRouter address',
                hintText: 'https://router.example.com',
              ),
              onSubmitted: (_) => _submitting ? null : _submit(),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Use API key directly'),
              subtitle: const Text('Skip browser OAuth sign-in'),
              value: _manualKey,
              onChanged: (v) => setState(() => _manualKey = v),
            ),
            if (_manualKey) ...<Widget>[
              const SizedBox(height: 8),
              TextField(
                controller: _apiKeyCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'API key',
                  hintText: 'nr_...',
                ),
                onSubmitted: (_) => _submitting ? null : _submit(),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: p.danger, fontSize: 12.5)),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_manualKey ? 'Save connection' : 'Continue'),
        ),
      ],
    );
  }
}
