import 'package:material_ui/material_ui.dart';

import '../../app/app_controller.dart';
import '../../l10n/gen/app_localizations.dart';
import 'broadcast_workspace_dialog.dart';
import 'docker_workspace_dialog.dart';
import 'recorder_player_dialog.dart';
import 'sftp_workspace_dialog.dart';

typedef ExtensionWorkspaceOpener =
    Future<void> Function(
      BuildContext context,
      NeoAccessController controller,
    );

typedef ExtensionLabelResolver = String Function(AppL10n l10n);

class ExtensionWorkspaceBinding {
  const ExtensionWorkspaceBinding({
    required this.open,
    this.localizedLabel,
  });

  final ExtensionWorkspaceOpener open;
  final ExtensionLabelResolver? localizedLabel;
}

/// Decoupled client-side Extension UI registry so [ExtensionsScreen] stays
/// 100% generic and never hardcodes plugin IDs. New plugins register their
/// optional workspace modal/view here without touching the screen layout.
class NeoExtensionUiRegistry {
  NeoExtensionUiRegistry._();

  static final Map<String, ExtensionWorkspaceBinding> _workspaces =
      <String, ExtensionWorkspaceBinding>{
        'session-recorder': ExtensionWorkspaceBinding(
          open: (context, controller) => showRecordingsWorkspaceDialog(
            context,
            controller: controller,
          ),
          localizedLabel: (t) => t.extensionsOpenRecordings,
        ),
        'sftp-manager': ExtensionWorkspaceBinding(
          open: (context, controller) => showSftpWorkspaceDialog(
            context,
            controller: controller,
          ),
        ),
        'docker-manager': ExtensionWorkspaceBinding(
          open: (context, controller) => showDockerWorkspaceDialog(
            context,
            controller: controller,
          ),
        ),
        'broadcast-runner': ExtensionWorkspaceBinding(
          open: (context, controller) => showBroadcastWorkspaceDialog(
            context,
            controller: controller,
          ),
        ),
      };

  static final Map<String, IconData> _icons = <String, IconData>{
    'videocam': Icons.videocam_outlined,
    'video_library': Icons.video_library_outlined,
    'power': Icons.power_settings_new_rounded,
    'shield': Icons.shield_outlined,
    'terminal': Icons.terminal_rounded,
    'folder': Icons.folder_outlined,
    'docker': Icons.inventory_2_outlined,
    'broadcast': Icons.campaign_outlined,
    'webhook': Icons.webhook_rounded,
    'open_in_new': Icons.open_in_new_rounded,
  };

  static void registerWorkspace(
    String extensionId,
    ExtensionWorkspaceBinding binding,
  ) {
    _workspaces[extensionId] = binding;
  }

  static void registerIcon(String token, IconData icon) {
    _icons[token] = icon;
  }

  static IconData resolveIcon(String token) =>
      _icons[token] ?? Icons.extension_outlined;

  static ExtensionWorkspaceBinding? workspaceFor(String extensionId) =>
      _workspaces[extensionId];
}
