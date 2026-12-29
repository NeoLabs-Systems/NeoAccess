import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import 'qr_scanner_stub.dart' if (dart.library.js_interop) 'qr_scanner_web.dart'
    as scanner;

/// Opens the camera QR scanner and, on scan, resolves the challenge and
/// displays the NeoLabs device approval confirmation dialog.
Future<void> startQrLoginApprovalFlow(
  BuildContext context,
  NeoAccessController controller,
) async {
  final scanned = await scanner.openCameraQrScanner(context);
  if (scanned == null || !context.mounted) return;
  final uri = Uri.tryParse(scanned);
  final challenge = uri?.queryParameters['challenge']?.trim() ?? '';
  final secret = uri?.queryParameters['secret']?.trim() ?? '';
  if (challenge.isEmpty || secret.isEmpty) {
    showNeoToast(context, AppL10n.of(context).qrApproveInvalid, isError: true);
    return;
  }
  await showQrApprovalConfirmDialog(
    context,
    controller,
    challengeId: challenge,
    secret: secret,
  );
}

/// Resolves a QR login challenge (marking it scanned) and lets the signed-in
/// user explicitly approve or decline the requesting device.
Future<void> showQrApprovalConfirmDialog(
  BuildContext context,
  NeoAccessController controller, {
  required String challengeId,
  required String secret,
}) async {
  final t = AppL10n.of(context);
  Map<String, dynamic> details;
  try {
    details = await controller.api.resolveQrLogin(challengeId, secret);
  } catch (e) {
    if (context.mounted) showNeoToast(context, e.toString(), isError: true);
    return;
  }
  if (!context.mounted) return;

  final device = (details['requestedDevice'] as Map?)?['label']?.toString() ?? '';
  final location = (details['requestLocation'] as Map?)?['label']?.toString() ?? '';

  final decision = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final p = paletteOf(ctx);
      return AlertDialog(
        title: Text(t.settingsQrApproveDeviceTitle),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                t.settingsQrApproveDeviceDesc,
                style: TextStyle(fontSize: 13.5, color: p.textSecondary),
              ),
              if (device.isNotEmpty || location.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.bgTertiary,
                    borderRadius: BorderRadius.circular(NeoRadius.control),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (device.isNotEmpty)
                        Text(
                          device,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                      if (location.isNotEmpty)
                        Text(
                          location,
                          style: TextStyle(fontSize: 12.5, color: p.textMuted),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.settingsQrDecline),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.qrApproveButton),
          ),
        ],
      );
    },
  );

  if (decision == true) {
    try {
      await controller.api.approveQrLogin(challengeId, secret);
      if (context.mounted) showNeoToast(context, t.qrApproveSuccess);
    } catch (e) {
      if (context.mounted) showNeoToast(context, e.toString(), isError: true);
    }
  } else if (decision == false) {
    try {
      await controller.api.declineQrLogin(challengeId, secret);
    } catch (_) {}
  }
}
