import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';

class _NeoAccessAgentTransport implements NeoAgentTransport {
  _NeoAccessAgentTransport(this.controller);

  final NeoAccessController controller;

  static const Set<String> _mutatingTools = <String>{
    'create_server',
    'update_server',
    'delete_server',
    'create_group',
    'create_snippet',
    'delete_snippet',
  };

  @override
  Future<Map<String, dynamic>> view() => controller.api.assistantView();

  @override
  Future<Map<String, dynamic>> events(int after) async {
    final data = await controller.api.assistantEvents(after);
    final list = (data['events'] as List?) ?? const <dynamic>[];
    final changed = list.whereType<Map<String, dynamic>>().any(
      (ev) =>
          ev['type'] == 'tool.end' &&
          ev['failed'] != true &&
          _mutatingTools.contains(ev['tool']),
    );
    if (changed) {
      unawaited(controller.refreshWorkspace());
    }
    return data;
  }

  @override
  Future<void> send(String text) => controller.api.assistantSend(text);

  @override
  Future<void> decide(String approvalId, {required bool approve}) =>
      controller.api.assistantDecide(approvalId, approve: approve);

  @override
  Future<void> reset() => controller.api.assistantReset();

  @override
  Future<void> stop() => controller.api.assistantStop();
}

/// Wraps the authenticated NeoAccess shell in [NeoAssistantHost] with the
/// NeoAgent-style animated dot-matrix mascot in the bottom-right corner.
/// Only visible when AI is enabled server-wide AND opted in under Settings › AI.
class NeoAccessAssistantOverlay extends StatefulWidget {
  const NeoAccessAssistantOverlay({
    super.key,
    required this.controller,
    required this.child,
  });

  final NeoAccessController controller;
  final Widget child;

  @override
  State<NeoAccessAssistantOverlay> createState() =>
      _NeoAccessAssistantOverlayState();
}

class _NeoAccessAssistantOverlayState extends State<NeoAccessAssistantOverlay> {
  late final NeoAgentSession _session;

  static const Map<String, IconData> _toolIcons = <String, IconData>{
    'list_servers': Icons.dns_outlined,
    'list_groups': Icons.folder_outlined,
    'test_server': Icons.network_check_rounded,
    'list_snippets': Icons.code_rounded,
    'list_extensions': Icons.extension_outlined,
    'create_server': Icons.add_box_outlined,
    'update_server': Icons.edit_outlined,
    'delete_server': Icons.delete_outline_rounded,
    'create_group': Icons.create_new_folder_outlined,
    'ssh_exec': Icons.terminal_rounded,
    'create_snippet': Icons.post_add_rounded,
    'delete_snippet': Icons.delete_outline_rounded,
  };

  static const List<NeoAssistantStarter> _starters = <NeoAssistantStarter>[
    NeoAssistantStarter(
      icon: Icons.monitor_heart_outlined,
      title: 'Check server status',
      caption: 'List my servers and test connectivity',
      prompt: 'List my servers and test if they are reachable.',
    ),
    NeoAssistantStarter(
      icon: Icons.terminal_rounded,
      title: 'Run an SSH command',
      caption: 'Inspect uptime, disk usage, or logs over SSH',
      prompt: 'List my SSH servers so I can run a quick health check command.',
    ),
    NeoAssistantStarter(
      icon: Icons.add_box_outlined,
      title: 'Add a new server',
      caption: 'Create an SSH, SFTP, Docker, VNC, or Proxmox host',
      prompt: 'Help me add a new server to NeoAccess.',
    ),
    NeoAssistantStarter(
      icon: Icons.code_rounded,
      title: 'Create a snippet',
      caption: 'Save a reusable shell command for quick execution',
      prompt: 'Create a useful system diagnostics snippet for Linux servers.',
    ),
  ];

  NeoAssistantStrings _strings() => NeoAssistantStrings(
    title: 'NeoAccess Assistant',
    subtitle: '/ neoaccess',
    eyebrow: 'NEOACCESS · AI',
    greeting: 'How can I help with your servers?',
    intro:
        'I can inspect and manage your servers, create snippets, and run SSH commands end-to-end (always asking your approval before changing anything or running commands).',
    placeholder: 'Ask to inspect servers, run SSH commands, create snippets…',
    statusLine: widget.controller.aiAvailable
        ? 'Connected via NeoRouter · ${widget.controller.aiModel}'
        : 'NeoRouter not connected yet',
    sendHint: 'Enter to send',
    launcherTooltip: 'NeoAccess AI Assistant',
    closeLabel: 'Close',
    newChat: 'New chat',
    thinking: 'Working…',
    stepsCount: (n) => n == 1 ? '1 step' : '$n steps',
    waitingForOk: 'Waiting for your approval',
    allowOnce: 'Allow once',
    notNow: 'Not now',
    copy: 'Copy',
    copied: 'Copied',
    failed: 'Request failed',
    messageLabel: 'Message',
    sendLabel: 'Send',
  );

  @override
  void initState() {
    super.initState();
    _session = NeoAgentSession(
      transport: _NeoAccessAgentTransport(widget.controller),
      strings: _strings(),
      icons: _toolIcons,
    );
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = _strings();
    _session.strings = strings;
    return NeoAssistantHost(
      enabled: widget.controller.showAssistant,
      controller: _session.controller,
      strings: strings,
      avatarBuilder: neoMascotAvatar(product: 'NeoAccess'),
      starters: _starters,
      child: widget.child,
    );
  }
}
