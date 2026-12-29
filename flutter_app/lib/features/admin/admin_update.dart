import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../core/api_client.dart';
import '../../l10n/gen/app_localizations.dart';

/// Shared NeoLabs server update controller wired to NeoAccess's admin API.
NeoUpdateController createNeoAccessUpdateController(NeoAccessApi api) =>
    NeoUpdateController(
      NeoUpdateApi(
        status: api.updateStatus,
        check: api.checkForUpdate,
        start: api.startUpdate,
        setChannel: api.setUpdateChannel,
        failureOf: (error) => error is NeoApiException
            ? (status: error.statusCode, message: error.message)
            : null,
      ),
    );

NeoUpdateStrings neoAccessUpdateStrings(AppL10n t) => NeoUpdateStrings(
      title: t.updatesTitle,
      description: t.updatesHint,
      versionLabel: t.adminMetricVersion,
      channelLabel: t.updateChannel,
      channelHint: t.updateChannelHint,
      stable: t.channelStable,
      beta: t.channelBeta,
      checkNow: t.updateCheckNow,
      neverChecked: t.updateNeverChecked,
      checkedAt: (time) => t.lastChecked(_formatAgo(t, time)),
      upToDate: t.updateUpToDate,
      checkFailed: t.updateCheckFailed,
      details: t.updateDetails,
      blocked: (reason) => reason == 'container'
          ? (title: t.updateContainerTitle, hint: t.updateContainerHint)
          : (title: t.updateNotGitTitle, hint: t.updateNotGitHint),
      readyTitle: (version) => '${t.updateReadyTitle} ($version)',
      readySubtitle: (installed, channel) =>
          '${t.updateReadySubtitle} ($installed · $channel)',
      whatsNew: t.updateWhatsNew,
      updateNow: t.updateNow,
      confirmTitle: (version) => '${t.updateConfirmTitle} ($version)',
      confirmMessage: t.updateConfirmMessage,
      cancel: t.commonCancel,
      updatingTitle: t.updatingTitle,
      updatingToTitle: t.updatingToTitle,
      reconnecting: t.updateReconnecting,
      handsOff: t.updateHandsOff,
      doneTitle: (version) => '${t.updateDoneTitle} ($version)',
      doneReloading: t.updateDoneReloading,
      reload: t.updateReload,
      failedTitle: t.updateFailedTitle,
      close: t.commonClose,
      retry: t.updateRetry,
    );

String _formatAgo(AppL10n t, DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inSeconds < 45) return t.timeJustNow;
  if (diff.inMinutes < 60) return t.timeMinutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return t.timeHoursAgo(diff.inHours);
  return t.timeDaysAgo(diff.inDays);
}
