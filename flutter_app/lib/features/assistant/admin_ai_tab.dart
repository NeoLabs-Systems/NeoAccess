import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import 'neorouter_card.dart';

/// Admin › Providers tab, aligned with NeoCloud & NeoAgent:
/// NeoRouter provider connection first, followed by server-wide AI Assistant
/// controls and default model selection.
class AdminAiTab extends StatefulWidget {
  const AdminAiTab({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<AdminAiTab> createState() => _AdminAiTabState();
}

class _AdminAiTabState extends State<AdminAiTab> {
  bool _loading = true;
  bool _saving = false;
  bool _enabled = false;
  String _model = 'auto:default';
  List<Map<String, dynamic>> _models = const <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final cfg = await widget.controller.api.adminAiConfig();
      final models = await widget.controller.api.aiModels();
      if (!mounted) return;
      setState(() {
        _enabled = cfg['enabled'] == true;
        _model = (cfg['model'] as String?) ?? 'auto:default';
        _models = models;
      });
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save({bool? enabled, String? model}) async {
    final t = AppL10n.of(context);
    setState(() => _saving = true);
    try {
      final cfg = await widget.controller.api.updateAdminAiConfig(
        enabled: enabled,
        model: model,
      );
      await widget.controller.refreshAiStatus();
      if (!mounted) return;
      setState(() {
        _enabled = cfg['enabled'] == true;
        _model = (cfg['model'] as String?) ?? 'auto:default';
      });
      showNeoToast(context, t.aiAdminSaved);
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final modelIds = _models.map((m) => '${m['id'] ?? ''}').toList();
    final selectedModel = modelIds.contains(_model)
        ? _model
        : (modelIds.isNotEmpty ? modelIds.first : 'auto:default');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoRouterConnectCard(
          controller: widget.controller,
          scope: 'server',
          onChanged: () => unawaited(_load()),
        ),
        NeoSettingsGroup(
          palette: p,
          title: t.aiAdminTitle,
          description: t.aiAdminDescription,
          trailing: IconButton(
            tooltip: t.commonRefresh,
            onPressed: _saving ? null : () => unawaited(_load()),
            icon: const Icon(Icons.refresh_rounded, size: 19),
          ),
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: t.aiAdminEnable,
              description: t.aiAdminEnableDescription,
              control: Switch(
                value: _enabled,
                onChanged: _saving
                    ? null
                    : (v) => unawaited(_save(enabled: v)),
              ),
            ),
            if (_models.isNotEmpty)
              NeoSettingsRow(
                palette: p,
                label: t.aiAdminDefaultModel,
                description: t.aiAdminDefaultModelDescription,
                control: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: DropdownButtonFormField<String>(
                    initialValue: selectedModel,
                    isDense: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final m in _models)
                        DropdownMenuItem<String>(
                          value: '${m['id'] ?? ''}',
                          child: Text(
                            '${m['name'] ?? m['id'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (v) {
                            if (v != null) unawaited(_save(model: v));
                          },
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
