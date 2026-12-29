import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import 'oauth_redirect.dart';

const Map<String, ({String title, String description, IconData icon})>
kOAuthScopeMeta = <String, ({String title, String description, IconData icon})>{
  'servers:read': (
    title: 'Read servers & groups',
    description:
        'List servers, folders, and test TCP reachability (never secrets).',
    icon: Icons.dns_outlined,
  ),
  'servers:write': (
    title: 'Manage servers & groups',
    description: 'Create, edit, and delete servers and folders.',
    icon: Icons.edit_note_outlined,
  ),
  'ssh:exec': (
    title: 'Run SSH commands',
    description: 'Execute non-interactive commands on your SSH servers.',
    icon: Icons.terminal_outlined,
  ),
  'snippets:read': (
    title: 'Read snippets',
    description: 'List saved command snippets.',
    icon: Icons.code_outlined,
  ),
  'snippets:write': (
    title: 'Manage snippets',
    description: 'Create and delete command snippets.',
    icon: Icons.playlist_add_outlined,
  ),
  'extensions:read': (
    title: 'Read extensions',
    description: 'Inspect installed extensions and enabled state.',
    icon: Icons.extension_outlined,
  ),
};

enum _ConnectStep { code, loading, ask, approved, denied, failed }

/// NeoRouter-style "Connect with NeoAccess" OAuth 2.0 approval screen.
/// Opened via `/app/?connect=<ref>`, `/app/?connect_error=<msg>`, or directly
/// from Settings > Connected apps & API to enter a device code.
class ConnectAppScreen extends StatefulWidget {
  const ConnectAppScreen({
    super.key,
    required this.controller,
    this.initialReference,
    this.initialError,
    required this.onDone,
  });

  final NeoAccessController controller;
  final String? initialReference;
  final String? initialError;
  final VoidCallback onDone;

  @override
  State<ConnectAppScreen> createState() => _ConnectAppScreenState();
}

class _ConnectAppScreenState extends State<ConnectAppScreen> {
  final TextEditingController _code = TextEditingController();
  _ConnectStep _step = _ConnectStep.loading;
  Map<String, dynamic>? _request;
  Set<String> _selectedScopes = <String>{};
  List<String> _availableScopes = kOAuthScopeMeta.keys.toList();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final err = widget.initialError?.trim() ?? '';
    final ref = widget.initialReference?.trim() ?? '';
    if (err.isNotEmpty) {
      _step = _ConnectStep.failed;
      _error = err;
    } else if (ref.isEmpty) {
      _step = _ConnectStep.code;
    } else {
      _load(ref);
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load(String reference) async {
    final cleaned = reference.trim();
    if (cleaned.isEmpty) {
      setState(() => _error = 'Enter the code shown by the app or agent.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final req = await widget.controller.api.describeOAuthRequest(cleaned);
      final requested = ((req['scopes'] as List?) ?? const <dynamic>[])
          .whereType<String>()
          .toSet();
      final available = ((req['availableScopes'] as List?) ?? const <dynamic>[])
          .whereType<String>()
          .toList();
      if (!mounted) return;
      setState(() {
        _request = req;
        if (available.isNotEmpty) {
          _availableScopes = available;
        }
        _selectedScopes = requested.isNotEmpty
            ? requested
            : <String>{'servers:read'};
        _step = _ConnectStep.ask;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is NeoApiException ? e.message : '$e';
        if (_step != _ConnectStep.code) {
          _step = _ConnectStep.failed;
        }
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _answer(bool approve) async {
    final id = (_request?['id'] as String?) ?? '';
    if (id.isEmpty) return;
    if (approve && _selectedScopes.isEmpty) {
      setState(() => _error = 'Select at least one permission scope.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final redirect = approve
          ? await widget.controller.api.approveOAuthRequest(
              id,
              scopes: _selectedScopes.toList(),
            )
          : await widget.controller.api.denyOAuthRequest(id);
      if (redirect != null && redirect.isNotEmpty) {
        navigateSameTab(redirect);
        return;
      }
      if (!mounted) return;
      setState(
        () => _step = approve ? _ConnectStep.approved : _ConnectStep.denied,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is NeoApiException ? e.message : '$e';
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _finish() {
    clearConnectQueryFromUrl();
    widget.onDone();
  }

  Widget _errorBox(NeoLabsPalette p, String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(NeoRadius.control),
        border: Border.all(color: p.danger.withValues(alpha: 0.4)),
      ),
      child: Text(
        message,
        style: TextStyle(fontSize: 13, color: p.danger),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final compact = MediaQuery.sizeOf(context).width < NeoBreakpoints.mobile;
    return NeoAuthBackdrop(
      palette: p,
      child: NeoAuthPage(
        palette: p,
        compact: compact,
        children: <Widget>[
          NeoAuthCard(
            palette: p,
            compact: compact,
            mark: const NeoAccessBrandMark(size: 52),
            markSize: 52,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _buildStep(context, p),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStep(BuildContext context, NeoLabsPalette p) {
    final name = (_request?['name'] as String?) ?? 'External app';
    final clientId = (_request?['clientId'] as String?) ?? '';
    final redirectMap = _request?['redirect'] as Map<String, dynamic>?;
    final redirectHost = (redirectMap?['host'] as String?) ?? '';

    switch (_step) {
      case _ConnectStep.loading:
        return const <Widget>[
          Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
          ),
        ];

      case _ConnectStep.code:
        return <Widget>[
          NeoAuthHeading(
            palette: p,
            title: 'Connect an app or agent',
            subtitle:
                'Enter the 8-character code displayed by your CLI, agent, or NeoAgent integration.',
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: kNeoFontMono,
              package: kNeoFontPackage,
              fontSize: 20,
              letterSpacing: 3,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
            decoration: const InputDecoration(
              labelText: 'Device code',
              hintText: 'ABCD-EFGH',
            ),
            onSubmitted: (_) => _load(_code.text),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            _errorBox(p, _error!),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : () => _load(_code.text),
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Continue'),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: _finish, child: const Text('Cancel')),
        ];

      case _ConnectStep.ask:
        return <Widget>[
          NeoAuthHeading(
            palette: p,
            title: 'Connect $name?',
            subtitle: redirectHost.isNotEmpty
                ? 'This app ($clientId) will receive a scoped NeoAccess API key and return to $redirectHost.'
                : 'This app ($clientId) is asking for a scoped NeoAccess API key on your account.',
          ),
          const SizedBox(height: 18),
          Text(
            'PERMISSIONS',
            style: TextStyle(
              fontFamily: kNeoFontMono,
              package: kNeoFontPackage,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.5,
              color: p.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: p.bgSecondary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: <Widget>[
                for (int i = 0; i < _availableScopes.length; i++) ...<Widget>[
                  if (i > 0) Divider(height: 1, color: p.border),
                  _ScopeTile(
                    scope: _availableScopes[i],
                    selected: _selectedScopes.contains(_availableScopes[i]),
                    onChanged: (v) {
                      setState(() {
                        if (v) {
                          _selectedScopes.add(_availableScopes[i]);
                        } else {
                          _selectedScopes.remove(_availableScopes[i]);
                        }
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            _errorBox(p, _error!),
          ],
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _answer(false),
                  child: const Text('Deny'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : () => _answer(true),
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Approve'),
                ),
              ),
            ],
          ),
        ];

      case _ConnectStep.approved:
        return <Widget>[
          Icon(Icons.check_circle_outline, size: 44, color: p.accent),
          const SizedBox(height: 12),
          NeoAuthHeading(
            palette: p,
            title: '$name connected',
            subtitle:
                'You can return to $name now. Revoke its access anytime under Settings → Connected apps & API.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _finish,
            child: const Text('Open NeoAccess'),
          ),
        ];

      case _ConnectStep.denied:
        return <Widget>[
          Icon(Icons.block_outlined, size: 44, color: p.textSecondary),
          const SizedBox(height: 12),
          NeoAuthHeading(
            palette: p,
            title: 'Request denied',
            subtitle: '$name was not granted access to your NeoAccess account.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _finish,
            child: const Text('Open NeoAccess'),
          ),
        ];

      case _ConnectStep.failed:
        return <Widget>[
          Icon(Icons.error_outline, size: 44, color: p.danger),
          const SizedBox(height: 12),
          NeoAuthHeading(
            palette: p,
            title: 'Connection failed',
            subtitle:
                _error ?? 'This connection request is invalid or has expired.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _finish,
            child: const Text('Open NeoAccess'),
          ),
        ];
    }
  }
}

class _ScopeTile extends StatelessWidget {
  const _ScopeTile({
    required this.scope,
    required this.selected,
    required this.onChanged,
  });

  final String scope;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final meta = kOAuthScopeMeta[scope];
    return InkWell(
      onTap: () => onChanged(!selected),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: <Widget>[
            Checkbox(
              value: selected,
              onChanged: (v) => onChanged(v ?? false),
            ),
            const SizedBox(width: 6),
            Icon(
              meta?.icon ?? Icons.key_outlined,
              size: 18,
              color: p.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    meta?.title ?? scope,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  if (meta != null)
                    Text(
                      meta.description,
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
