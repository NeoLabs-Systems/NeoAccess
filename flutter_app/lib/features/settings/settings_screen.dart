import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final user = controller.user;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 40),
          children: <Widget>[
            const NeoAccessPageHeader(
              eyebrow: 'Workspace',
              title: 'Einstellungen',
              subtitle: 'Erscheinungsbild, Account und Server-Status.',
            ),
            const SizedBox(height: 24),
            NeoSettingsGroup(
              palette: p,
              title: 'Erscheinungsbild',
              description: 'NeoLabs Control-Surface-Farbschema (Paper / Deep Olive).',
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Theme-Modus',
                          style: neoSectionTitleStyle(p),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: controller.themeController,
                        builder: (context, _) => SegmentedButton<ThemeMode>(
                          segments: const <ButtonSegment<ThemeMode>>[
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Hell'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dunkel'),
                            ),
                          ],
                          selected: <ThemeMode>{controller.themeController.mode},
                          onSelectionChanged: (s) =>
                              controller.themeController.setMode(s.first),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            NeoSettingsGroup(
              palette: p,
              title: 'Account',
              children: <Widget>[
                ListTile(
                  title: Text(user?.username ?? '-'),
                  subtitle: Text(
                    user?.email.isNotEmpty == true
                        ? user!.email
                        : (user?.isAdmin == true ? 'Administrator' : 'Benutzer'),
                  ),
                  trailing: OutlinedButton.icon(
                    onPressed: () => controller.logout(),
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Abmelden'),
                  ),
                ),
              ],
            ),
            NeoSettingsGroup(
              palette: p,
              title: 'System',
              children: <Widget>[
                ListTile(
                  title: const Text('NeoAccess Server'),
                  subtitle: Text(
                    'Version ${controller.serverVersion} · ${controller.hosts.length} Server · ${controller.credentials.length} Vault-Einträge',
                  ),
                  trailing: const ProtocolBadge(
                    protocol: HostProtocol.ssh,
                    compact: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
