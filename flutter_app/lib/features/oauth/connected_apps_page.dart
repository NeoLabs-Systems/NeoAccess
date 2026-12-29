import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import '../assistant/external_url.dart';
import 'connect_app_screen.dart';

/// Settings > Connected apps & API page.
/// Shows agent-friendly discovery URLs (/llms.txt, /api/docs, OAuth metadata),
/// a "Connect app by code" action, and scoped API keys / OAuth connections.
class ConnectedAppsPage extends StatefulWidget {
  const ConnectedAppsPage({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<ConnectedAppsPage> createState() => _ConnectedAppsPageState();
}

class _ConnectedAppsPageState extends State<ConnectedAppsPage> {
  List<Map<String, dynamic>> _keys = <Map<String, dynamic>>[];
  List<String> _validScopes = kOAuthScopeMeta.keys.toList();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _origin {
    final base = Uri.base;
    if (base.hasScheme && (base.scheme == 'http' || base.scheme == 'https')) {
      return base.origin;
    }
    return '';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.controller.api.listApiKeys();
      final keys = ((res['keys'] as List?) ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .toList();
      final scopes = ((res['scopes'] as List?) ?? const <dynamic>[])
          .whereType<String>()
          .toList();
      if (!mounted) return;
      setState(() {
        _keys = keys;
        if (scopes.isNotEmpty) _validScopes = scopes;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is NeoApiException ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showNeoToast(context, '$label copied');
  }

  Future<void> _openConnectByCode() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (ctx) => ConnectAppScreen(
          controller: widget.controller,
          onDone: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
    await _load();
  }

  Future<void> _createKeyDialog() async {
    final nameCtrl = TextEditingController();
    final selected = <String>{
      'servers:read',
      'snippets:read',
      'extensions:read',
    };
    final created = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final p = paletteOf(ctx);
          return AlertDialog(
            title: const Text('Create API key'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Key name',
                        hintText: 'e.g. NeoAgent, CI Runner, Local CLI',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'SCOPES',
                      style: TextStyle(
                        fontFamily: kNeoFontMono,
                        package: kNeoFontPackage,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.4,
                        color: p.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final scope in _validScopes)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: selected.contains(scope),
                        title: Text(kOAuthScopeMeta[scope]?.title ?? scope),
                        subtitle: Text(
                          kOAuthScopeMeta[scope]?.description ?? scope,
                          style: TextStyle(
                            fontSize: 12,
                            color: p.textSecondary,
                          ),
                        ),
                        onChanged: (v) {
                          setDlgState(() {
                            if (v == true) {
                              selected.add(scope);
                            } else {
                              selected.remove(scope);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () async {
                        final name = nameCtrl.text.trim().isEmpty
                            ? 'API Key'
                            : nameCtrl.text.trim();
                        final res = await widget.controller.api.createApiKey(
                          name: name,
                          scopes: selected.toList(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(res);
                      },
                child: const Text('Create'),
              ),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    if (created == null || !mounted) return;
    final token = (created['token'] as String?) ?? '';
    await _load();
    if (!mounted || token.isEmpty) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = paletteOf(ctx);
        return AlertDialog(
          title: const Text('Save your API key'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Copy this key now. For security, it will not be shown again.',
                  style: TextStyle(fontSize: 13.5, color: p.textSecondary),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.bgSecondary,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                  ),
                  child: SelectableText(
                    token,
                    style: TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 13,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            OutlinedButton.icon(
              onPressed: () => _copy(token, 'API key'),
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: const Text('Copy key'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _revokeKey(String id, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Revoke "$name"?'),
        content: const Text(
          'Any app or agent using this key will immediately lose access.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await widget.controller.api.deleteApiKey(id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final origin = _origin;
    final discoveryUrl = '$origin/.well-known/oauth-authorization-server';
    final docsUrl = '$origin/api/docs';
    final llmsUrl = '$origin/llms.txt';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: 'Agent & OAuth discovery',
          description:
              'External agents (including NeoAgent) can discover this server automatically via OAuth 2.0 (Device Flow or PKCE) and read the Markdown reference.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _EndpointRow(
                    label: 'Agent guide (llms.txt)',
                    url: llmsUrl,
                    onCopy: () => _copy(llmsUrl, 'llms.txt URL'),
                  ),
                  const SizedBox(height: 8),
                  _EndpointRow(
                    label: 'API docs & reference',
                    url: docsUrl,
                    onCopy: () => _copy(docsUrl, 'API Docs URL'),
                    onOpen: () => openExternalUrl(docsUrl),
                  ),
                  const SizedBox(height: 8),
                  _EndpointRow(
                    label: 'OAuth 2.0 metadata',
                    url: discoveryUrl,
                    onCopy: () => _copy(discoveryUrl, 'OAuth metadata URL'),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: _openConnectByCode,
                        icon: const Icon(Icons.qr_code_2_outlined, size: 18),
                        label: const Text('Connect app by code'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _createKeyDialog,
                        icon: const Icon(Icons.key_outlined, size: 18),
                        label: const Text('Create API key'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        NeoSettingsGroup(
          palette: p,
          title: 'Connected apps & API keys',
          description:
              'Scoped keys issued via OAuth or created manually. Revoke any key immediately if no longer needed.',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _error != null
                  ? Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.danger.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(NeoRadius.control),
                        border: Border.all(
                          color: p.danger.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(fontSize: 13, color: p.danger),
                      ),
                    )
                  : _keys.isEmpty
                  ? Text(
                      'No connected apps or API keys yet.',
                      style: TextStyle(fontSize: 13.5, color: p.textSecondary),
                    )
                  : Column(
                      children: <Widget>[
                        for (int i = 0; i < _keys.length; i++) ...<Widget>[
                          if (i > 0) Divider(height: 20, color: p.border),
                          _ApiKeyRow(
                            item: _keys[i],
                            onRevoke: () => _revokeKey(
                              (_keys[i]['id'] as String?) ?? '',
                              (_keys[i]['name'] as String?) ?? 'API Key',
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

class _EndpointRow extends StatelessWidget {
  const _EndpointRow({
    required this.label,
    required this.url,
    required this.onCopy,
    this.onOpen,
  });

  final String label;
  final String url;
  final VoidCallback onCopy;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.bgSecondary,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  url,
                  style: TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 12.5,
                    color: p.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (onOpen != null)
            IconButton(
              tooltip: 'Open',
              onPressed: onOpen,
              icon: Icon(
                Icons.open_in_new_rounded,
                size: 17,
                color: p.textSecondary,
              ),
            ),
          IconButton(
            tooltip: 'Copy',
            onPressed: onCopy,
            icon: Icon(Icons.copy_outlined, size: 17, color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ApiKeyRow extends StatelessWidget {
  const _ApiKeyRow({required this.item, required this.onRevoke});

  final Map<String, dynamic> item;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final name = (item['name'] as String?) ?? 'API Key';
    final clientId = (item['clientId'] as String?) ?? '';
    final prefix = (item['keyPrefix'] as String?) ?? '';
    final scopes = ((item['scopes'] as List?) ?? const <dynamic>[])
        .whereType<String>()
        .toList();
    final lastUsed = (item['lastUsedAt'] as String?) ?? '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.bgSecondary,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.border),
          ),
          child: Icon(
            clientId.isNotEmpty ? Icons.apps_outlined : Icons.key_outlined,
            size: 18,
            color: p.accent,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  if (clientId.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'OAuth · $clientId',
                        style: TextStyle(
                          fontFamily: kNeoFontMono,
                          package: kNeoFontPackage,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: p.accent,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                lastUsed.isNotEmpty
                    ? '$prefix  ·  Last used $lastUsed'
                    : '$prefix  ·  Never used',
                style: TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 12,
                  color: p.textSecondary,
                ),
              ),
              if (scopes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    for (final s in scopes)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.bgSecondary,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          s,
                          style: TextStyle(
                            fontFamily: kNeoFontMono,
                            package: kNeoFontPackage,
                            fontSize: 11,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        TextButton(
          onPressed: onRevoke,
          style: TextButton.styleFrom(foregroundColor: p.danger),
          child: const Text('Revoke'),
        ),
      ],
    );
  }
}
