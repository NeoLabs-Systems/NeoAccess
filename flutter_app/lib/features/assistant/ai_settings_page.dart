import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import 'neorouter_card.dart';

/// Settings › AI page, modeled after NeoCloud's Settings › AI.
/// Lets each account opt into the NeoAgent-style bottom-right AI assistant,
/// pick a preferred model, and optionally connect a personal NeoRouter.
class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _models = const <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await widget.controller.refreshAiStatus();
      final models = await widget.controller.api.aiModels();
      if (mounted) setState(() => _models = models);
    } catch (_) {
      // Ignore model fetch error when NeoRouter is not yet connected.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    setState(() => _saving = true);
    try {
      await widget.controller.updateUserAiSettings(enabled: enabled);
      if (mounted) {
        showNeoToast(
          context,
          enabled ? 'AI Assistant enabled' : 'AI Assistant disabled',
        );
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
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setModel(String model) async {
    setState(() => _saving = true);
    try {
      await widget.controller.updateUserAiSettings(model: model);
      if (mounted) showNeoToast(context, 'Model updated');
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
    final c = widget.controller;
    final isAdmin = c.user?.isAdmin == true;

    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (!c.aiServerEnabled) {
      return NeoAccessEmptyState(
        icon: Icons.auto_awesome_outlined,
        title: 'AI Assistant is turned off',
        description: isAdmin
            ? 'Enable the AI Assistant and connect NeoRouter under Admin › AI to make it available for accounts.'
            : 'An administrator has not enabled the AI Assistant on this server yet.',
        action: isAdmin
            ? FilledButton.icon(
                onPressed: () {
                  c.setAdminTab('ai');
                  c.setTab(AppTab.admin);
                },
                icon: const Icon(Icons.admin_panel_settings_outlined, size: 17),
                label: const Text('Open Admin › AI'),
              )
            : null,
      );
    }

    final modelIds = _models.map((m) => '${m['id'] ?? ''}').toList();
    final selectedModel = modelIds.contains(c.aiModel)
        ? c.aiModel
        : (modelIds.isNotEmpty ? modelIds.first : 'auto:default');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NeoSettingsGroup(
          palette: p,
          title: 'AI Assistant',
          description:
              'Adds a NeoAgent-style assistant button in the bottom-right corner that can inspect and manage your servers, run SSH commands with your approval, and create snippets.',
          children: <Widget>[
            NeoSettingsRow(
              palette: p,
              label: 'Enable AI Assistant',
              description: c.aiAvailable
                  ? 'Show the AI Assistant launcher on this account.'
                  : 'Connect NeoRouter (in Admin › AI or below) to start chatting.',
              control: Switch(
                value: c.aiUserEnabled,
                onChanged: _saving ? null : (v) => unawaited(_setEnabled(v)),
              ),
            ),
            if (_models.isNotEmpty)
              NeoSettingsRow(
                palette: p,
                label: 'Model',
                description: 'Model used for assistant replies and tool calls.',
                control: SizedBox(
                  width: 240,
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
                            if (v != null) unawaited(_setModel(v));
                          },
                  ),
                ),
              ),
          ],
        ),
        NeoRouterConnectCard(
          controller: c,
          scope: 'user',
          onChanged: () => unawaited(_load()),
        ),
      ],
    );
  }
}
