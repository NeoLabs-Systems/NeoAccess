import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../core/widgets.dart';
import '../features/console/console_screen.dart';
import '../features/hosts/hosts_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/snippets/snippets_screen.dart';
import '../features/vault/vault_screen.dart';
import 'app_controller.dart';
import 'command_palette.dart';

class _OpenCommandPaletteIntent extends Intent {
  const _OpenCommandPaletteIntent();
}

class NeoAccessShell extends StatelessWidget {
  const NeoAccessShell({super.key, required this.controller});

  final NeoAccessController controller;

  Widget _buildBody() {
    switch (controller.activeTab) {
      case AppTab.servers:
        return HostsScreen(controller: controller);
      case AppTab.console:
        return ConsoleScreen(controller: controller);
      case AppTab.vault:
        return VaultScreen(controller: controller);
      case AppTab.snippets:
        return SnippetsScreen(controller: controller);
      case AppTab.settings:
        return SettingsScreen(controller: controller);
    }
  }

  String _tabTitle(AppTab tab) {
    switch (tab) {
      case AppTab.servers:
        return 'Server';
      case AppTab.console:
        return 'Konsole';
      case AppTab.vault:
        return 'Vault';
      case AppTab.snippets:
        return 'Snippets';
      case AppTab.settings:
        return 'Einstellungen';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final openSessions = controller.sessions.length;
    final user = controller.user;

    final sidebar = NeoSidebarShell(
      palette: p,
      header: NeoSidebarBrandCard(
        palette: p,
        logo: const NeoAccessBrandMark(size: 34),
        appName: 'NeoAccess',
        eyebrow: 'CONTROL SURFACE',
        trailing: IconButton(
          tooltip: 'Schnellzugriff (Strg/Cmd + K)',
          onPressed: () => showNeoAccessCommandPalette(context, controller),
          icon: Icon(Icons.search_rounded, size: 18, color: p.textSecondary),
        ),
      ),
      items: <Widget>[
        NeoSidebarButton(
          palette: p,
          label: 'Server',
          icon: Icons.dns_outlined,
          active: controller.activeTab == AppTab.servers,
          trailing: controller.hosts.isNotEmpty
              ? _SidebarCountBadge(count: controller.hosts.length)
              : null,
          onTap: () => controller.setTab(AppTab.servers),
        ),
        NeoSidebarButton(
          palette: p,
          label: 'Konsole',
          icon: Icons.terminal_rounded,
          active: controller.activeTab == AppTab.console,
          trailing: openSessions > 0
              ? _SidebarCountBadge(count: openSessions, highlight: true)
              : null,
          onTap: () => controller.setTab(AppTab.console),
        ),
        NeoSidebarButton(
          palette: p,
          label: 'Vault',
          icon: Icons.key_outlined,
          active: controller.activeTab == AppTab.vault,
          onTap: () => controller.setTab(AppTab.vault),
        ),
        NeoSidebarButton(
          palette: p,
          label: 'Snippets',
          icon: Icons.code_rounded,
          active: controller.activeTab == AppTab.snippets,
          onTap: () => controller.setTab(AppTab.snippets),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: InkWell(
            onTap: () => showNeoAccessCommandPalette(context, controller),
            borderRadius: BorderRadius.circular(NeoRadius.control),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: p.bgTertiary,
                borderRadius: BorderRadius.circular(NeoRadius.control),
                border: Border.all(color: p.border),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.search_rounded, size: 15, color: p.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Schnellsuche...',
                      style: TextStyle(fontSize: 12.5, color: p.textMuted),
                    ),
                  ),
                  Text(
                    '⌘K',
                    style: TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 11,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      footer: NeoSidebarAccountCard(
        palette: p,
        name: user?.username ?? 'Account',
        subtitle: user?.isAdmin == true ? 'Administrator' : 'Workspace',
        active: controller.activeTab == AppTab.settings,
        trailing: Icon(Icons.tune_rounded, size: 17, color: p.textMuted),
        onTap: () => controller.setTab(AppTab.settings),
      ),
    );

    final body = _buildBody();

    final content = controller.focusMode && controller.activeTab == AppTab.console
        ? Scaffold(backgroundColor: p.bgPrimary, body: body)
        : NeoResponsiveShell(
            palette: p,
            sidebar: sidebar,
            body: body,
            title: Text(_tabTitle(controller.activeTab)),
            actions: <Widget>[
              IconButton(
                tooltip: 'Schnellsuche (Strg/Cmd + K)',
                onPressed: () => showNeoAccessCommandPalette(context, controller),
                icon: const Icon(Icons.search_rounded),
              ),
            ],
            mobileBottomBar: NavigationBar(
              selectedIndex: controller.activeTab.index.clamp(0, 3),
              onDestinationSelected: (idx) =>
                  controller.setTab(AppTab.values[idx]),
              destinations: <NavigationDestination>[
                const NavigationDestination(
                  icon: Icon(Icons.dns_outlined),
                  label: 'Server',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: openSessions > 0,
                    label: Text('$openSessions'),
                    child: const Icon(Icons.terminal_rounded),
                  ),
                  label: 'Konsole',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.key_outlined),
                  label: 'Vault',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.code_rounded),
                  label: 'Snippets',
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
