import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../l10n/gen/app_localizations.dart';
import 'external_url.dart';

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
/// NeoAgent-style animated dot-matrix mascot in the bottom-right corner and
/// Markdown formatting matching NeoRouter & neolabs-flutter.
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
  final GlobalKey _childKey = GlobalKey();
  NeoAgentSession? _session;
  String? _sessionFor;

  static final NeoAssistantAvatarBuilder _avatar = neoMascotAvatar(
    product: 'NeoAccess',
  );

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

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  NeoAgentSession _sessionOf(NeoAssistantStrings strings, String language) {
    final who = '${widget.controller.user?.id}/$language';
    if (_session == null || _sessionFor != who) {
      _session?.dispose();
      _sessionFor = who;
      _session = NeoAgentSession(
        transport: _NeoAccessAgentTransport(widget.controller),
        strings: strings,
        onLink: _openLink,
        icons: _toolIcons,
      )..load();
    }
    return _session!..strings = strings;
  }

  void _openLink(String target) {
    final normalized = target.trim().toLowerCase();
    for (final tab in AppTab.values) {
      if (tab.name == normalized) {
        if (tab == AppTab.admin && widget.controller.user?.isAdmin != true) {
          return;
        }
        widget.controller.setTab(tab);
        if (MediaQuery.sizeOf(context).width < NeoBreakpoints.mobile) {
          _session?.controller.hide();
        }
        return;
      }
    }
    if (target.startsWith('http://') || target.startsWith('https://')) {
      openExternalUrl(target);
    }
  }

  List<NeoAssistantStarter> _starters(AppL10n t) => <NeoAssistantStarter>[
    NeoAssistantStarter(
      icon: Icons.monitor_heart_outlined,
      title: t.assistStartStatusTitle,
      caption: t.assistStartStatusCaption,
      prompt: t.assistStartStatusPrompt,
    ),
    NeoAssistantStarter(
      icon: Icons.terminal_rounded,
      title: t.assistStartSshTitle,
      caption: t.assistStartSshCaption,
      prompt: t.assistStartSshPrompt,
    ),
    NeoAssistantStarter(
      icon: Icons.add_box_outlined,
      title: t.assistStartAddTitle,
      caption: t.assistStartAddCaption,
      prompt: t.assistStartAddPrompt,
    ),
    NeoAssistantStarter(
      icon: Icons.code_rounded,
      title: t.assistStartSnippetTitle,
      caption: t.assistStartSnippetCaption,
      prompt: t.assistStartSnippetPrompt,
    ),
  ];

  NeoAssistantStrings _strings(AppL10n t, Locale locale) {
    final now = DateTime.now();
    final tag = locale.toLanguageTag();
    return NeoAssistantStrings(
      title: t.assistTitle,
      subtitle: '/ neoaccess',
      eyebrow:
          '${DateFormat.EEEE(tag).format(now)} · ${DateFormat.MMMd(tag).format(now)}',
      greeting: now.hour < 12
          ? t.assistMorning
          : now.hour < 18
          ? t.assistAfternoon
          : t.assistEvening,
      intro: t.assistIntro,
      placeholder: t.assistPlaceholder,
      statusLine: widget.controller.aiAvailable
          ? t.assistStatusConnected(widget.controller.aiModel)
          : t.assistStatusDisconnected,
      sendHint: t.assistSendHint,
      launcherTooltip: t.assistOpen,
      closeLabel: t.commonClose,
      newChat: t.assistNewChat,
      thinking: t.assistThinking,
      stepsCount: t.assistSteps,
      waitingForOk: t.assistWaiting,
      allowOnce: t.assistAllow,
      notNow: t.assistNotNow,
      copy: t.commonCopy,
      copied: t.commonCopied,
      failed: t.assistFailed,
      messageLabel: t.assistMessage,
      sendLabel: t.assistSend,
    );
  }

  Widget _buildMarkdown(BuildContext context, String text) {
    final p = paletteOf(context);
    final body = TextStyle(fontSize: 14.5, height: 1.55, color: p.textPrimary);
    final mono = TextStyle(
      fontFamily: kNeoFontMono,
      package: kNeoFontPackage,
      fontSize: 12.5,
      height: 1.5,
      color: p.textPrimary,
    );
    return MarkdownBody(
      data: text,
      selectable: true,
      onTapLink: (_, href, _) {
        if (href != null && href.isNotEmpty) {
          openExternalUrl(href);
        }
      },
      styleSheet: MarkdownStyleSheet(
        p: body,
        strong: body.copyWith(fontWeight: FontWeight.w600),
        em: body.copyWith(fontStyle: FontStyle.italic),
        a: body.copyWith(
          color: p.accent,
          decoration: TextDecoration.underline,
          decorationColor: p.accent,
        ),
        h1: body.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
        h2: body.copyWith(fontSize: 16.5, fontWeight: FontWeight.w700),
        h3: body.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        h4: body.copyWith(fontWeight: FontWeight.w600),
        h1Padding: const EdgeInsets.only(top: 6),
        h2Padding: const EdgeInsets.only(top: 6),
        h3Padding: const EdgeInsets.only(top: 4),
        blockSpacing: 10,
        listBullet: body,
        listIndent: 20,
        code: mono.copyWith(backgroundColor: p.bgTertiary),
        codeblockPadding: const EdgeInsets.all(12),
        codeblockDecoration: BoxDecoration(
          color: p.bgTertiary,
          borderRadius: BorderRadius.circular(NeoRadius.control),
          border: Border.all(color: p.border),
        ),
        blockquote: body.copyWith(color: p.textSecondary),
        blockquotePadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: p.accent.withValues(alpha: 0.6), width: 3),
          ),
        ),
        // Tables keep their natural width and scroll sideways in the bubble.
        tableColumnWidth: const IntrinsicColumnWidth(),
        tableHead: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: p.textPrimary,
        ),
        tableBody: TextStyle(fontSize: 12.5, color: p.textPrimary),
        tableBorder: TableBorder.all(color: p.border),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 4,
        ),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.border)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = KeyedSubtree(key: _childKey, child: widget.child);
    if (!widget.controller.showAssistant || widget.controller.user == null) {
      if (_session != null) {
        _session!.dispose();
        _session = null;
        _sessionFor = null;
      }
      return child;
    }
    final t = AppL10n.of(context);
    final locale = Localizations.localeOf(context);
    final strings = _strings(t, locale);
    final session = _sessionOf(strings, locale.languageCode);
    return NeoAssistantHost(
      enabled: true,
      controller: session.controller,
      strings: strings,
      avatarBuilder: _avatar,
      textBuilder: _buildMarkdown,
      onLink: _openLink,
      starters: _starters(t),
      child: child,
    );
  }
}
