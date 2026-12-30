// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppL10nEn extends AppL10n {
  AppL10nEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'NeoAccess';

  @override
  String get appSubtitle =>
      'Self-hosted workspace for SSH, VNC/ARD, Proxmox and IP-KVM.';

  @override
  String get navServers => 'Servers';

  @override
  String get navConsole => 'Console';

  @override
  String get navSnippets => 'Snippets';

  @override
  String get navAdmin => 'Admin';

  @override
  String get navSettings => 'Settings';

  @override
  String get navQuickSearch => 'Search';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonCreate => 'Create';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonClose => 'Close';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get commonConnect => 'Connect';

  @override
  String get commonDisconnect => 'Disconnect';

  @override
  String get commonTest => 'Test';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonCopied => 'Copied';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonSearch => 'Search';

  @override
  String get commonAll => 'All';

  @override
  String get commonYes => 'Yes';

  @override
  String get commonNo => 'No';

  @override
  String get commonActive => 'Active';

  @override
  String get commonDisabled => 'Disabled';

  @override
  String get commonEnabled => 'Enabled';

  @override
  String get commonUnknown => 'Unknown';

  @override
  String get commonLoading => 'Loading…';

  @override
  String get commonBack => 'Back';

  @override
  String get commonOr => 'or';

  @override
  String get commonServerUnreachable => 'Server unreachable';

  @override
  String get authSignIn => 'Sign in';

  @override
  String get authCreateAccount => 'Create account';

  @override
  String get authCreateAdminAccount => 'Create admin account';

  @override
  String get authSignInTitle => 'Sign in to NeoAccess';

  @override
  String get authSetupTitle => 'Set up NeoAccess';

  @override
  String get authSetupSubtitle =>
      'Create the first administrator account for this instance.';

  @override
  String get authUsername => 'Username';

  @override
  String get authUsernameOrEmail => 'Username or email';

  @override
  String get authEmail => 'Email';

  @override
  String get authEmailOptional => 'Email (optional)';

  @override
  String get authPassword => 'Password';

  @override
  String get authTotpCode => 'Two-factor code';

  @override
  String get authTotpHint =>
      'Enter the 6-digit code from your authenticator app.';

  @override
  String get authSubmitSignIn => 'Sign in';

  @override
  String get authSubmitCreate => 'Create account';

  @override
  String get authSwitchToRegister => 'Create a new account';

  @override
  String get authSwitchToSignIn => 'Already have an account? Sign in';

  @override
  String get authSignOut => 'Sign out';

  @override
  String get authUsernamePasswordRequired =>
      'Please enter your username and password.';

  @override
  String get authTotpRequired =>
      'Please enter your 6-digit authenticator code.';

  @override
  String get serverSetupTitle => 'Connect to your server';

  @override
  String get serverSetupSubtitle =>
      'Enter the address you open NeoAccess with in your browser.';

  @override
  String get serverAddress => 'Server address';

  @override
  String get serverConnect => 'Connect';

  @override
  String get serverChange => 'Change server';

  @override
  String get serverAddressInvalid =>
      'Enter a valid address, for example https://access.example.com or 192.168.1.20:8090.';

  @override
  String serverNotNeoAccess(String address) {
    return '$address answered, but it is not a NeoAccess server.';
  }

  @override
  String serverConnectFailed(String address) {
    return 'Could not connect to $address. Check the address and that the server is running. If it does not use HTTPS, start the address with http://.';
  }

  @override
  String get qrSignIn => 'Sign in with QR code';

  @override
  String get qrSignInHint =>
      'Scan with a signed-in device to approve this browser.';

  @override
  String qrRefreshesIn(String seconds) {
    return 'Refreshes in ${seconds}s';
  }

  @override
  String get qrWaitingForCode => 'Waiting for code…';

  @override
  String get qrSignInNewCode => 'New code';

  @override
  String get qrShowCode => 'Show QR code';

  @override
  String get qrSignInDeclined => 'QR sign-in request was declined.';

  @override
  String qrSignInScanned(String device) {
    return 'Waiting for approval on $device…';
  }

  @override
  String get qrApproveTitle => 'Approve QR sign-in';

  @override
  String get qrApproveDescription =>
      'Paste a NeoAccess QR sign-in link from another screen to approve it with your signed-in account.';

  @override
  String get qrApproveFieldLabel => 'QR sign-in link';

  @override
  String get qrApproveFieldHint =>
      'http://…/app/?qr_login=1&challenge=…&secret=…';

  @override
  String get qrApproveButton => 'Approve sign-in';

  @override
  String get qrApproveSuccess => 'Sign-in approved.';

  @override
  String get qrApproveInvalid => 'Invalid QR sign-in link.';

  @override
  String get hostsTitle => 'Servers';

  @override
  String get hostsSubtitle =>
      'SSH, VNC/ARD, Proxmox VE and IP-KVM targets in one place.';

  @override
  String get hostsAddServer => 'Add server';

  @override
  String get hostsNewGroup => 'New group';

  @override
  String get hostsGroupName => 'Group name';

  @override
  String get hostsFilterAll => 'All';

  @override
  String get hostsFilterRemote => 'Remote';

  @override
  String get hostsFilterPlatforms => 'Platforms';

  @override
  String get hostsEmptyTitle => 'No servers yet';

  @override
  String get hostsEmptyDescription =>
      'Add your first SSH host, VNC desktop, Proxmox cluster or IP-KVM.';

  @override
  String get hostsNoMatches => 'No servers match your filter.';

  @override
  String get hostsDeleteConfirmTitle => 'Delete server?';

  @override
  String hostsDeleteConfirmBody(String name) {
    return 'Remove \"$name\" from your inventory? Saved credentials for this host will also be deleted.';
  }

  @override
  String hostsTestOk(int latency) {
    return 'Reachable ($latency ms)';
  }

  @override
  String get hostsTestFailed => 'Unreachable';

  @override
  String get hostsAuthSaved => 'Saved';

  @override
  String get hostsAuthNone => 'Prompt';

  @override
  String get hostEditorAddTitle => 'Add server';

  @override
  String get hostEditorEditTitle => 'Edit server';

  @override
  String get hostEditorSectionConnection => 'Connection';

  @override
  String get hostEditorSectionAuth => 'Authentication';

  @override
  String get hostEditorSectionAdvanced => 'Advanced';

  @override
  String get hostEditorCategory => 'Category';

  @override
  String get hostEditorCategoryRemote => 'Remote access';

  @override
  String get hostEditorCategoryPlatform => 'Platform / Hypervisor';

  @override
  String get hostEditorProtocol => 'Protocol';

  @override
  String get hostEditorName => 'Display name';

  @override
  String get hostEditorHostname => 'Hostname or IP';

  @override
  String get hostEditorPort => 'Port';

  @override
  String get hostEditorGroup => 'Group';

  @override
  String get hostEditorNoGroup => 'No group';

  @override
  String get hostEditorAuthMethod => 'Auth method';

  @override
  String get hostEditorAuthPassword => 'Password';

  @override
  String get hostEditorAuthKey => 'SSH private key';

  @override
  String get hostEditorAuthToken => 'API token';

  @override
  String get hostEditorAuthNone => 'None / Interactive';

  @override
  String get hostEditorUsername => 'Username';

  @override
  String get hostEditorTokenId => 'Token ID (e.g. root@pam!neoaccess)';

  @override
  String get hostEditorSecretPassword => 'Password';

  @override
  String get hostEditorSecretKey => 'Private key (PEM / OpenSSH)';

  @override
  String get hostEditorSecretToken => 'API token secret';

  @override
  String get hostEditorSecretKeepHint => 'Leave blank to keep saved secret';

  @override
  String get hostEditorPassphrase => 'Key passphrase (optional)';

  @override
  String get hostEditorTags => 'Tags (comma-separated)';

  @override
  String get hostEditorNotes => 'Notes';

  @override
  String get hostEditorScheme => 'Scheme';

  @override
  String get hostEditorTlsVerify => 'Verify TLS certificate';

  @override
  String get hostEditorKeepalive => 'Keepalive interval (seconds)';

  @override
  String get hostEditorTimeout => 'Connect timeout (seconds)';

  @override
  String get hostEditorStartupCmd => 'Startup command (optional)';

  @override
  String get hostEditorTestConnection => 'Test connection';

  @override
  String get hostEditorValidationRequired => 'Name and hostname are required.';

  @override
  String get consoleTitle => 'Console';

  @override
  String get consoleEmptyTitle => 'No active sessions';

  @override
  String get consoleEmptyDescription =>
      'Pick a server to open an interactive SSH terminal, VNC/ARD desktop or Proxmox view.';

  @override
  String get consoleFocusMode => 'Focus mode';

  @override
  String get consoleExitFocusMode => 'Exit focus';

  @override
  String get consoleQuickOpen => 'Open server';

  @override
  String get consoleConnecting => 'Connecting…';

  @override
  String get consoleConnected => 'Connected';

  @override
  String get consoleDisconnected => 'Disconnected';

  @override
  String get consoleConnectFailed => 'Could not connect to the server';

  @override
  String get consoleReconnect => 'Reconnect';

  @override
  String get consoleCopy => 'Copy selection';

  @override
  String get consolePaste => 'Paste';

  @override
  String get consoleKeyboard => 'Show keyboard';

  @override
  String get consoleScrollUp => 'Scroll up';

  @override
  String get consoleScrollDown => 'Scroll down';

  @override
  String get consoleQuality => 'Image quality';

  @override
  String get consoleQualityAuto => 'Auto';

  @override
  String get consoleQualityHigh => 'High';

  @override
  String get consoleQualityMedium => 'Medium';

  @override
  String get consoleQualityLow => 'Low';

  @override
  String get consoleRunSnippet => 'Run snippet';

  @override
  String get consoleProxmoxResources => 'Cluster resources';

  @override
  String get consoleProxmoxLoading => 'Loading Proxmox resources…';

  @override
  String get consoleProxmoxEmpty => 'No nodes, VMs or containers found.';

  @override
  String get consoleProxmoxStart => 'Start';

  @override
  String get consoleProxmoxShutdown => 'Shutdown';

  @override
  String get consoleProxmoxReboot => 'Reboot';

  @override
  String get consoleProxmoxStop => 'Stop';

  @override
  String consoleProxmoxActionSent(String action, String target) {
    return 'Action \"$action\" sent to $target.';
  }

  @override
  String get consoleJetKvmHint =>
      'Open JetKVM web interface in a new tab or configure an external URL.';

  @override
  String get consoleOpenExternal => 'Open web UI';

  @override
  String get snippetsTitle => 'Snippets';

  @override
  String get snippetsSubtitle =>
      'Reusable commands for instant execution on any SSH host.';

  @override
  String get snippetsAdd => 'New snippet';

  @override
  String get snippetsEdit => 'Edit snippet';

  @override
  String get snippetsEmptyTitle => 'No snippets yet';

  @override
  String get snippetsEmptyDescription =>
      'Save frequently used shell commands to run them with one click.';

  @override
  String get snippetsRun => 'Run';

  @override
  String get snippetsSendToConsole => 'Send to console';

  @override
  String get snippetsSelectHost => 'Run on server';

  @override
  String get snippetsNoSshHosts => 'Add an SSH server first to run snippets.';

  @override
  String get snippetsName => 'Name';

  @override
  String get snippetsDescription => 'Description';

  @override
  String get snippetsCommand => 'Command';

  @override
  String get snippetsTags => 'Tags (comma-separated)';

  @override
  String get snippetsRunning => 'Running…';

  @override
  String snippetsExitCode(int code) {
    return 'Exit $code';
  }

  @override
  String get snippetsNoOutput => '(no output)';

  @override
  String get adminTitle => 'Administration';

  @override
  String get adminSubtitle =>
      'Instance overview, user accounts, registration and audit log.';

  @override
  String get adminNavOverview => 'Overview';

  @override
  String get adminNavUsers => 'Users';

  @override
  String get adminNavAudit => 'Audit log';

  @override
  String get adminNavSettings => 'Instance';

  @override
  String get adminMetricUsers => 'Users';

  @override
  String get adminMetricServers => 'Servers';

  @override
  String get adminMetricActiveSessions => 'Active sessions';

  @override
  String get adminMetricVersion => 'Version';

  @override
  String get adminAddUser => 'Add user';

  @override
  String get adminRoleAdmin => 'Admin';

  @override
  String get adminRoleUser => 'Member';

  @override
  String get adminToggleAdmin => 'Admin privileges';

  @override
  String get adminToggleDisable => 'Disable account';

  @override
  String get adminToggleEnable => 'Enable account';

  @override
  String get adminDeleteUser => 'Delete user';

  @override
  String get adminAllowRegistration => 'Allow self-registration';

  @override
  String get adminAllowRegistrationDesc =>
      'Let new users create accounts on the sign-in screen.';

  @override
  String get adminAuditEmpty => 'No audit entries recorded yet.';

  @override
  String get adminMakeAdmin => 'Grant admin';

  @override
  String get settingsScopeAccount => 'Account';

  @override
  String get settingsScopeApp => 'App';

  @override
  String get settingsSearchHint => 'Search all settings';

  @override
  String get settingsPageProfile => 'Profile';

  @override
  String get settingsPageProfileDescription =>
      'Your username, email, role and signing out.';

  @override
  String get settingsPageSecurity => 'Sign-in & security';

  @override
  String get settingsPageSecurityDescription =>
      'Two-factor authentication and QR sign-in approval.';

  @override
  String get settingsPageGeneral => 'General';

  @override
  String get settingsPageGeneralDescription =>
      'Appearance and language for this browser.';

  @override
  String get settingsPageSystem => 'System';

  @override
  String get settingsPageSystemDescription =>
      'Server version, active workspace stats and connection details.';

  @override
  String get settingsProfileRole => 'Role';

  @override
  String get settingsProfileCreated => 'Member since';

  @override
  String get settingsProfileSignOutDesc =>
      'End your current session in this browser.';

  @override
  String get settings2faTitle => 'Two-factor authentication (TOTP)';

  @override
  String get settings2faEnabledDesc =>
      'Your account is protected with an authenticator app.';

  @override
  String get settings2faDisabledDesc =>
      'Add a second step with an authenticator app like 1Password, Authy or Google Authenticator.';

  @override
  String get settings2faEnableButton => 'Enable 2FA';

  @override
  String get settings2faStartSetup => 'Start setup';

  @override
  String get settings2faDisableButton => 'Disable 2FA';

  @override
  String get settings2faScanHint =>
      'Scan this QR code with your authenticator app or enter the secret manually:';

  @override
  String get settings2faCodeLabel => 'Authenticator code';

  @override
  String get settings2faConfirmEnable => 'Enable 2FA';

  @override
  String get settingsCurrentPassword => 'Current password';

  @override
  String get settings2faDisablePasswordLabel => 'Current password';

  @override
  String get settings2faEnabledSuccess => 'Two-factor authentication enabled.';

  @override
  String get settings2faDisabledSuccess =>
      'Two-factor authentication disabled.';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsAppearanceDesc =>
      'Choose how NeoAccess looks on this device.';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageDesc =>
      'Choose the display language for NeoAccess.';

  @override
  String get settingsLanguageSystem => 'System default';

  @override
  String get settingsLanguageEnglish => 'English';

  @override
  String get settingsLanguageGerman => 'Deutsch';

  @override
  String get settingsSystemServer => 'Server';

  @override
  String get settingsSystemVersion => 'Version';

  @override
  String get settingsSystemServersCount => 'Saved servers';

  @override
  String get settingsSystemOpenSessions => 'Open sessions';

  @override
  String get settingsUsernameDesc => 'Used to sign in to this server.';

  @override
  String get settingsThisDevice => 'This device';

  @override
  String get settingsFestiveTitle => 'Festive themes';

  @override
  String get settingsFestiveDesc =>
      'Show subtle seasonal effects like winter snow.';

  @override
  String get settingsQrTitle => 'QR sign-in';

  @override
  String get settingsScanLoginQr => 'Scan login QR';

  @override
  String get settingsScanLoginQrDesc =>
      'Scan QR login requests from signed-out devices and approve them from this session.';

  @override
  String get settingsQrCameraTitle => 'Scan QR code';

  @override
  String get settingsQrCameraHint =>
      'Point your camera at the QR code on the other screen.';

  @override
  String get settingsQrCameraUnavailable =>
      'Camera QR scanning is unavailable in this browser. Scan the code with your phone camera while signed in to approve.';

  @override
  String get settingsQrApproveDeviceTitle => 'Approve sign-in?';

  @override
  String get settingsQrApproveDeviceDesc =>
      'Allow this device to sign in to your account?';

  @override
  String get settingsQrDecline => 'Decline';

  @override
  String get hostEditorIgnoreTls => 'Ignore self-signed TLS certificate';

  @override
  String get hostEditorIgnoreTlsDesc =>
      'Recommended for homelab Proxmox VE nodes with self-signed certificates.';

  @override
  String get hostEditorSshPort => 'SSH port';

  @override
  String get hostEditorSshUser => 'SSH user (optional)';

  @override
  String get proxmoxIgnoreTlsRetry => 'Ignore TLS certificate & retry';

  @override
  String get proxmoxOpenSsh => 'SSH';

  @override
  String get hostsUngrouped => 'Ungrouped';

  @override
  String get hostsSortName => 'Name (A–Z)';

  @override
  String get hostsSortProtocol => 'Protocol';

  @override
  String get hostsServerStats => 'Server stats';

  @override
  String get statsLoading => 'Collecting live server stats…';

  @override
  String get statsCpu => 'CPU';

  @override
  String get statsMemory => 'Memory';

  @override
  String get statsDisk => 'Storage';

  @override
  String get statsUptime => 'Uptime';

  @override
  String get statsLoad => 'Load average';

  @override
  String get statsGuests => 'VMs & LXC';

  @override
  String statsCores(int count) {
    return '$count cores';
  }

  @override
  String statsGuestsActive(int running, int total) {
    return '$running / $total running';
  }

  @override
  String get statsTcpOnlyNote =>
      'Host is reachable. Live CPU, memory and storage telemetry is available for SSH and Proxmox VE hosts.';

  @override
  String get navExtensions => 'Extensions';

  @override
  String get extensionsTitle => 'Extensions';

  @override
  String get extensionsSubtitle =>
      'Modular plugins that extend NeoAccess with session recording, automation and integrations.';

  @override
  String get extensionsFilterAll => 'All';

  @override
  String get extensionsFilterEnabled => 'Enabled';

  @override
  String get extensionsFilterAvailable => 'Available';

  @override
  String get extensionsConfigure => 'Configure';

  @override
  String get extensionsOpenRecordings => 'Recordings';

  @override
  String get extensionsEmpty => 'No extensions match your filter.';

  @override
  String get recordingsTitle => 'Session Recordings';

  @override
  String get recordingsEmpty =>
      'No recordings captured yet. Enable Session Recorder and open an SSH or VNC session.';

  @override
  String get recordingsPlay => 'Replay';

  @override
  String get recordingsPause => 'Pause';

  @override
  String get recordingsRestart => 'Restart';

  @override
  String get hostsWakeButton => 'Wake';

  @override
  String hostsWakeSent(String name) {
    return 'Wake-on-LAN packet sent to $name.';
  }

  @override
  String get paletteHint => 'Jump to a server, snippet or page…';

  @override
  String get paletteEmpty => 'No matching results.';

  @override
  String get updatesTitle => 'Server updates';

  @override
  String get updatesHint =>
      'Check GitHub Releases for new NeoAccess server versions or switch release channels.';

  @override
  String get updateChannel => 'Release channel';

  @override
  String get updateChannelHint =>
      'Stable follows official releases; Beta includes preview builds.';

  @override
  String get channelStable => 'Stable';

  @override
  String get channelBeta => 'Beta';

  @override
  String get updateCheckNow => 'Check now';

  @override
  String get updateNeverChecked => 'Not checked yet';

  @override
  String lastChecked(String ago) {
    return 'Last checked $ago';
  }

  @override
  String get updateUpToDate => 'Up to date';

  @override
  String get updateCheckFailed =>
      'Couldn\'t reach GitHub Releases. Try again later.';

  @override
  String get updateDetails => 'Details';

  @override
  String get updateContainerTitle => 'Managed by container image';

  @override
  String get updateContainerHint =>
      'Pull the latest ghcr.io/neolabs-systems/neoaccess image and recreate the container to update.';

  @override
  String get updateNotGitTitle => 'Manual update required';

  @override
  String get updateNotGitHint =>
      'Download the latest NeoAccess binary from the Download Centre or GitHub Releases.';

  @override
  String get updateReadyTitle => 'Update available';

  @override
  String get updateReadySubtitle =>
      'A newer NeoAccess release is ready to install.';

  @override
  String get updateWhatsNew => 'What\'s new';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateConfirmTitle => 'Update NeoAccess now?';

  @override
  String get updateConfirmMessage =>
      'The server binary will be replaced and NeoAccess will briefly restart.';

  @override
  String get updatingTitle => 'Updating NeoAccess…';

  @override
  String updatingToTitle(String version) {
    return 'Updating to $version…';
  }

  @override
  String get updateReconnecting => 'Waiting for the server to come back…';

  @override
  String get updateHandsOff =>
      'You can keep this tab open — it will reconnect automatically.';

  @override
  String get updateDoneTitle => 'Update complete';

  @override
  String get updateDoneReloading => 'NeoAccess has been updated. Reloading…';

  @override
  String get updateReload => 'Reload';

  @override
  String get updateFailedTitle => 'Update failed';

  @override
  String get updateRetry => 'Retry';

  @override
  String get timeJustNow => 'just now';

  @override
  String timeMinutesAgo(int count) {
    return '${count}m ago';
  }

  @override
  String timeHoursAgo(int count) {
    return '${count}h ago';
  }

  @override
  String timeDaysAgo(int count) {
    return '${count}d ago';
  }

  @override
  String get settingsDisplayName => 'Display name';

  @override
  String get settingsDisplayNameDesc =>
      'Shown in the sidebar. Leave blank to use your username.';

  @override
  String get settingsDisplayNameSaved => 'Display name saved.';

  @override
  String settingsEmailCurrent(String email) {
    return 'Current email: $email';
  }

  @override
  String get settingsEmailNotSet => 'Not set';

  @override
  String get settingsEmailPasswordHelp =>
      'Required to add or change your account email.';

  @override
  String get settings2faOrRecoveryCode => '2FA or recovery code';

  @override
  String get settingsSaveEmail => 'Save email';

  @override
  String get settingsEmailSaved => 'Email address updated.';

  @override
  String get settingsYourData => 'Your data';

  @override
  String get settingsExportMyData => 'Export my data';

  @override
  String get settingsExportDesc =>
      'Download a JSON copy of your profile, server configs, and snippets (without secrets).';

  @override
  String get settingsExportButton => 'Export';

  @override
  String get settingsExportedToast => 'Account export downloaded.';

  @override
  String get settingsDeleteAccount => 'Delete account';

  @override
  String get settingsDeleteAccountDesc =>
      'Permanently delete your account, servers, snippets, and recordings.';

  @override
  String get settingsDeleteAccountTitle => 'Delete account permanently';

  @override
  String get settingsDeleteAccountMessage =>
      'This permanently erases all of your data and cannot be undone. Type your username to confirm.';

  @override
  String get settingsDeleteAdminBlocked =>
      'Administrator accounts cannot be deleted while you are the only admin.';

  @override
  String settingsTypeToConfirm(String phrase) {
    return 'Type \"$phrase\" to confirm';
  }

  @override
  String get settingsPasswordSection => 'Password';

  @override
  String get settingsNewPassword => 'New password';

  @override
  String get settingsConfirmNewPassword => 'Confirm new password';

  @override
  String get settingsChangePassword => 'Change password';

  @override
  String get settingsPasswordChanged =>
      'Password updated. Other sessions have been signed out.';

  @override
  String get settingsPasswordMismatch => 'The new passwords do not match.';

  @override
  String get settingsPasswordTooShort => 'Use at least 8 characters.';

  @override
  String get settingsActiveSessions => 'Active sessions';

  @override
  String get settingsActiveSessionsDesc =>
      'Devices currently signed in to your NeoAccess account.';

  @override
  String get settingsSessionRevoke => 'Revoke';

  @override
  String get settingsSessionSignOutAll => 'Sign out everywhere';

  @override
  String get settingsSessionEmpty => 'No active sessions found.';

  @override
  String settingsSessionLastSeen(String ago) {
    return 'Last seen $ago';
  }

  @override
  String get snippetsDefaultServer => 'Default server';

  @override
  String get snippetsAskWhenRunning => 'Ask when running';

  @override
  String get snippetsRunOnAnotherServer => 'Run on another server…';

  @override
  String get snippetsRunAgain => 'Run again';

  @override
  String get settingsPageConnectedApps => 'Connected apps & API';

  @override
  String get settingsPageConnectedAppsDesc =>
      'OAuth 2.0 apps, external agents, and scoped API keys.';

  @override
  String get settingsPageAi => 'AI';

  @override
  String get settingsPageAiDesc =>
      'AI assistant, model selection, and NeoRouter.';

  @override
  String get adminTabProviders => 'Providers';

  @override
  String get aiAdminTitle => 'AI Assistant';

  @override
  String get aiAdminDescription =>
      'Control whether accounts on this NeoAccess server can opt into the AI Assistant.';

  @override
  String get aiAdminEnable => 'Enable AI Assistant';

  @override
  String get aiAdminEnableDescription =>
      'Each account still turns it on for itself under Settings › AI.';

  @override
  String get aiAdminDefaultModel => 'Default model';

  @override
  String get aiAdminDefaultModelDescription =>
      'Used for accounts that have not picked a model.';

  @override
  String get aiAdminSaved => 'AI settings saved';

  @override
  String get aiDisabledTitle => 'AI Assistant is turned off';

  @override
  String get aiDisabledAdminDesc =>
      'Enable the AI Assistant and connect NeoRouter under Admin › Providers to make it available for accounts.';

  @override
  String get aiDisabledUserDesc =>
      'An administrator has not enabled the AI Assistant on this server yet.';

  @override
  String get aiOpenAdminProviders => 'Open Admin › Providers';

  @override
  String get aiUserDescription =>
      'Adds a NeoAgent-style assistant button in the bottom-right corner that can inspect and manage your servers, run SSH commands with your approval, and create snippets.';

  @override
  String get aiUserEnableDesc =>
      'Show the AI Assistant launcher on this account.';

  @override
  String get aiUserConnectHint =>
      'Connect NeoRouter (in Admin › Providers or below) to start chatting.';

  @override
  String get aiUserEnabledToast => 'AI Assistant enabled';

  @override
  String get aiUserDisabledToast => 'AI Assistant disabled';

  @override
  String get aiModelLabel => 'Model';

  @override
  String get aiModelDescription =>
      'Model used for assistant replies and tool calls.';

  @override
  String get aiModelUpdatedToast => 'Model updated';

  @override
  String get aiNeoRouterServerTitle => 'NeoRouter';

  @override
  String get aiNeoRouterServerDesc =>
      'Connect your NeoRouter once and every account here can use it for the AI Assistant.';

  @override
  String get aiNeoRouterUserTitle => 'Personal NeoRouter';

  @override
  String get aiNeoRouterUserDesc =>
      'Use your own NeoRouter instance for the AI Assistant.';

  @override
  String get aiNeoRouterServerInUse =>
      'This server already uses a NeoRouter for everyone. Connect your own to override it.';

  @override
  String get aiNeoRouterNotSetUp => 'Not set up';

  @override
  String get aiNeoRouterConnected => 'Connected';

  @override
  String get aiNeoRouterConnect => 'Connect';

  @override
  String get aiNeoRouterReconnect => 'Reconnect';

  @override
  String get aiNeoRouterDisconnect => 'Disconnect';

  @override
  String get aiNeoRouterChecking => 'Checking NeoRouter connection…';

  @override
  String aiNeoRouterWaiting(String code) {
    return 'Approve NeoAccess in NeoRouter · Code: $code';
  }

  @override
  String get aiNeoRouterOpenAgain => 'Open again';

  @override
  String get aiNeoRouterLinkCopied => 'Approval link copied to clipboard';

  @override
  String get aiNeoRouterConnectedToast => 'NeoRouter connected';

  @override
  String get aiNeoRouterDisconnectedToast => 'NeoRouter disconnected';

  @override
  String get aiNeoRouterDisconnectTitle => 'Disconnect NeoRouter?';

  @override
  String get aiNeoRouterDisconnectServerBody =>
      'NeoAccess stops using the server-wide NeoRouter. Accounts without a personal NeoRouter will lose AI access.';

  @override
  String get aiNeoRouterDisconnectUserBody =>
      'Disconnects your personal NeoRouter and falls back to the server default if available.';

  @override
  String get aiNeoRouterConnectTitle => 'Connect NeoRouter';

  @override
  String get aiNeoRouterConnectBody =>
      'Enter the address of your NeoRouter instance to sign in with one click, or supply an API key directly.';

  @override
  String get aiNeoRouterAddressLabel => 'NeoRouter address';

  @override
  String get aiNeoRouterManualKey => 'Use API key directly';

  @override
  String get aiNeoRouterManualKeyDesc => 'Skip browser OAuth sign-in';

  @override
  String get aiNeoRouterApiKeyLabel => 'API key';

  @override
  String get aiNeoRouterAddressRequired => 'Enter your NeoRouter address.';

  @override
  String get aiNeoRouterKeyRequired => 'Enter a NeoRouter API key.';

  @override
  String get aiNeoRouterSaveConnection => 'Save connection';

  @override
  String get aiNeoRouterContinue => 'Continue';

  @override
  String get assistTitle => 'NeoAccess Assistant';

  @override
  String get assistMorning => 'Good morning.';

  @override
  String get assistAfternoon => 'Good afternoon.';

  @override
  String get assistEvening => 'Good evening.';

  @override
  String get assistIntro =>
      'I can inspect and manage your servers, create snippets, and run SSH commands (always asking your approval before changing anything or running commands).';

  @override
  String get assistPlaceholder =>
      'Ask to inspect servers, run SSH commands, create snippets…';

  @override
  String assistStatusConnected(String model) {
    return 'Connected via NeoRouter · $model';
  }

  @override
  String get assistStatusDisconnected => 'NeoRouter not connected yet';

  @override
  String get assistSendHint => 'Enter to send';

  @override
  String get assistOpen => 'NeoAccess AI Assistant';

  @override
  String get assistNewChat => 'New chat';

  @override
  String get assistThinking => 'Working…';

  @override
  String assistSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count steps',
      one: '1 step',
    );
    return '$_temp0';
  }

  @override
  String get assistWaiting => 'Waiting for your approval';

  @override
  String get assistAllow => 'Allow once';

  @override
  String get assistNotNow => 'Not now';

  @override
  String get assistFailed => 'Request failed';

  @override
  String get assistMessage => 'Message';

  @override
  String get assistSend => 'Send';

  @override
  String get assistStartStatusTitle => 'Check server status';

  @override
  String get assistStartStatusCaption =>
      'List my servers and test connectivity';

  @override
  String get assistStartStatusPrompt =>
      'List my servers and test if they are reachable.';

  @override
  String get assistStartSshTitle => 'Run an SSH command';

  @override
  String get assistStartSshCaption =>
      'Inspect uptime, disk usage, or logs over SSH';

  @override
  String get assistStartSshPrompt =>
      'List my SSH servers so I can run a quick health check command.';

  @override
  String get assistStartAddTitle => 'Add a new server';

  @override
  String get assistStartAddCaption =>
      'Create an SSH, SFTP, Docker, VNC, or Proxmox host';

  @override
  String get assistStartAddPrompt => 'Help me add a new server to NeoAccess.';

  @override
  String get assistStartSnippetTitle => 'Create a snippet';

  @override
  String get assistStartSnippetCaption =>
      'Save a reusable shell command for quick execution';

  @override
  String get assistStartSnippetPrompt =>
      'Create a useful system diagnostics snippet for Linux servers.';
}
