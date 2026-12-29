import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../core/widgets.dart';
import '../features/admin/admin_screen.dart';
import '../features/console/console_screen.dart';
import '../features/extensions/extensions_screen.dart';
import '../features/hosts/hosts_screen.dart';
import '../features/settings/qr_scanner_dialog.dart';
import '../features/settings/settings_screen.dart';
import '../features/snippets/snippets_screen.dart';
import '../l10n/gen/app_localizations.dart';
import 'app_controller.dart';
import 'command_palette.dart';

class _OpenCommandPaletteIntent extends Intent {
  const _OpenCommandPaletteIntent();
}

class NeoAccessShell extends StatefulWidget {
  const NeoAccessShell({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<NeoAccessShell> createState() => _NeoAccessShellState();
}

class _NeoAccessShellState extends State<NeoAccessShell> {
  static bool _handledInitialQr = false;

  NeoAccessController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    if (!_handledInitialQr) {
      final qp = Uri.base.queryParameters;
      final challenge = qp['challenge']?.trim() ?? '';
      final secret = qp['secret']?.trim() ?? '';
      if (qp['qr_login'] == '1' && challenge.isNotEmpty && secret.isNotEmpty) {
        _handledInitialQr = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(
              showQrApprovalConfirmDialog(
                context,
                controller,
                challengeId: challenge,
                secret: secret,
              ),
            );
          }
        });
      }
    }
  }

  Widget _buildBody() {
    switch (controller.activeTab) {
      case AppTab.servers:
        return HostsScreen(controller: controller);
      case AppTab.console:
        return ConsoleScreen(controller: controller);
      case AppTab.snippets:
        return SnippetsScreen(controller: controller);
      case AppTab.extensions:
        return ExtensionsScreen(controller: controller);
      case AppTab.admin:
        return controller.user?.isAdmin == true
            ? AdminScreen(controller: controller)
            : HostsScreen(controller: controller);
      case AppTab.settings:
        return SettingsScreen(controller: controller);
    }
  }

  String _tabTitle(AppL10n t, AppTab tab) {
    switch (tab) {
      case AppTab.servers:
        return t.navServers;
      case AppTab.console:
        return t.navConsole;
      case AppTab.snippets:
        return t.navSnippets;
      case AppTab.extensions:
        return t.navExtensions;
      case AppTab.admin:
        return t.navAdmin;
      case AppTab.settings:
        return t.navSettings;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final openSessions = controller.sessions.length;
    final user = controller.user;
    final settingsActive = controller.activeTab == AppTab.settings;

    final sidebar = NeoSidebarShell(
      palette: p,
      header: NeoSidebarBrandCard(
        palette: p,
        logo: const NeoAccessBrandMark(size: 38),
        appName: t.appTitle,
        eyebrow: 'CONTROL SURFACE',
      ),
      items: <Widget>[
        NeoSidebarButton(
          palette: p,
          label: t.navServers,
          icon: Icons.dns_outlined,
          active: controller.activeTab == AppTab.servers,
          trailing: controller.hosts.isNotEmpty
              ? _SidebarCountBadge(count: controller.hosts.length)
              : null,
          onTap: () => controller.setTab(AppTab.servers),
        ),
        NeoSidebarButton(
          palette: p,
          label: t.navConsole,
          icon: Icons.terminal_rounded,
          active: controller.activeTab == AppTab.console,
          trailing: openSessions > 0
              ? _SidebarCountBadge(count: openSessions, highlight: true)
              : null,
          onTap: () => controller.setTab(AppTab.console),
        ),
        NeoSidebarButton(
          palette: p,
          label: t.navSnippets,
          icon: Icons.code_rounded,
          active: controller.activeTab == AppTab.snippets,
          onTap: () => controller.setTab(AppTab.snippets),
        ),
        NeoSidebarButton(
          palette: p,
          label: t.navExtensions,
          icon: Icons.extension_outlined,
          active: controller.activeTab == AppTab.extensions,
          trailing: controller.enabledExtensionsCount > 0
              ? _SidebarCountBadge(
                  count: controller.enabledExtensionsCount,
                  highlight: true,
                )
              : null,
          onTap: () => controller.setTab(AppTab.extensions),
        ),
        if (user?.isAdmin == true)
          NeoSidebarButton(
            palette: p,
            label: t.navAdmin,
            icon: Icons.admin_panel_settings_outlined,
            active: controller.activeTab == AppTab.admin,
            onTap: () => controller.setTab(AppTab.admin),
          ),
      ],
      footer: NeoSidebarAccountCard(
        palette: p,
        name: user?.username ?? t.settingsPageProfile,
        subtitle: t.navSettings,
        active: settingsActive,
        trailing: Icon(
          Icons.settings_outlined,
          size: 17,
          color: settingsActive ? p.accent : p.textSecondary,
        ),
        onTap: () => controller.setTab(AppTab.settings),
      ),
    );

    final body = _buildBody();

    const mobileTabs = <AppTab>[
      AppTab.servers,
      AppTab.console,
      AppTab.snippets,
      AppTab.settings,
    ];
    final mobileSelectedIdx = mobileTabs.indexOf(controller.activeTab);

    final content =
        controller.focusMode && controller.activeTab == AppTab.console
        ? Scaffold(backgroundColor: p.bgPrimary, body: body)
        : NeoResponsiveShell(
            palette: p,
            sidebar: sidebar,
            body: body,
            title: Text(_tabTitle(t, controller.activeTab)),
            mobileBottomBar: NavigationBar(
              selectedIndex: mobileSelectedIdx >= 0 ? mobileSelectedIdx : 0,
              onDestinationSelected: (idx) =>
                  controller.setTab(mobileTabs[idx]),
              destinations: <NavigationDestination>[
                NavigationDestination(
                  icon: const Icon(Icons.dns_outlined),
                  label: t.navServers,
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: openSessions > 0,
                    label: Text('$openSessions'),
                    child: const Icon(Icons.terminal_rounded),
                  ),
                  label: t.navConsole,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.code_rounded),
                  label: t.navSnippets,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.settings_outlined),
                  label: t.navSettings,
                ),
              ],
            ),
          );

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _OpenCommandPaletteIntent(),
        SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _OpenCommandPaletteIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _OpenCommandPaletteIntent: CallbackAction<_OpenCommandPaletteIntent>(
            onInvoke: (_) {
              showNeoAccessCommandPalette(context, controller);
              return null;
            },
          ),
        },
        child: content,
      ),
    );
  }
}

class _SidebarCountBadge extends StatelessWidget {
  const _SidebarCountBadge({required this.count, this.highlight = false});

  final int count;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: highlight ? p.accent : p.bgTertiary,
        borderRadius: BorderRadius.circular(NeoRadius.pill),
        border: Border.all(
          color: highlight ? p.accent : p.border,
        ),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontFamily: kNeoFontMono,
          package: kNeoFontPackage,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: highlight ? p.onAccent : p.textMuted,
        ),
      ),
    );
  }
}
