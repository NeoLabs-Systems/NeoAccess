import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppL10n
/// returned by `AppL10n.of(context)`.
///
/// Applications need to include `AppL10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppL10n.localizationsDelegates,
///   supportedLocales: AppL10n.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppL10n.supportedLocales
/// property.
abstract class AppL10n {
  AppL10n(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppL10n of(BuildContext context) {
    return Localizations.of<AppL10n>(context, AppL10n)!;
  }

  static const LocalizationsDelegate<AppL10n> delegate = _AppL10nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'NeoAccess'**
  String get appTitle;

  /// No description provided for @appSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Self-hosted workspace for SSH, VNC/ARD, Proxmox and IP-KVM.'**
  String get appSubtitle;

  /// No description provided for @navServers.
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get navServers;

  /// No description provided for @navConsole.
  ///
  /// In en, this message translates to:
  /// **'Console'**
  String get navConsole;

  /// No description provided for @navSnippets.
  ///
  /// In en, this message translates to:
  /// **'Snippets'**
  String get navSnippets;

  /// No description provided for @navAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get navAdmin;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navQuickSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navQuickSearch;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get commonCreate;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get commonEdit;

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @commonRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get commonRefresh;

  /// No description provided for @commonConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get commonConnect;

  /// No description provided for @commonDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get commonDisconnect;

  /// No description provided for @commonTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get commonTest;

  /// No description provided for @commonCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get commonCopy;

  /// No description provided for @commonCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get commonCopied;

  /// No description provided for @commonAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get commonAdd;

  /// No description provided for @commonSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get commonSearch;

  /// No description provided for @commonAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get commonAll;

  /// No description provided for @commonYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get commonYes;

  /// No description provided for @commonNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get commonNo;

  /// No description provided for @commonActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get commonActive;

  /// No description provided for @commonDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get commonDisabled;

  /// No description provided for @commonEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get commonEnabled;

  /// No description provided for @commonUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get commonUnknown;

  /// No description provided for @commonLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get commonLoading;

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @commonOr.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get commonOr;

  /// No description provided for @commonServerUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Server unreachable'**
  String get commonServerUnreachable;

  /// No description provided for @authSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSignIn;

  /// No description provided for @authCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authCreateAccount;

  /// No description provided for @authCreateAdminAccount.
  ///
  /// In en, this message translates to:
  /// **'Create admin account'**
  String get authCreateAdminAccount;

  /// No description provided for @authSignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to NeoAccess'**
  String get authSignInTitle;

  /// No description provided for @authSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up NeoAccess'**
  String get authSetupTitle;

  /// No description provided for @authSetupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create the first administrator account for this instance.'**
  String get authSetupSubtitle;

  /// No description provided for @authUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get authUsername;

  /// No description provided for @authUsernameOrEmail.
  ///
  /// In en, this message translates to:
  /// **'Username or email'**
  String get authUsernameOrEmail;

  /// No description provided for @authEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmail;

  /// No description provided for @authEmailOptional.
  ///
  /// In en, this message translates to:
  /// **'Email (optional)'**
  String get authEmailOptional;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authTotpCode.
  ///
  /// In en, this message translates to:
  /// **'Two-factor code'**
  String get authTotpCode;

  /// No description provided for @authTotpHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app.'**
  String get authTotpHint;

  /// No description provided for @authSubmitSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSubmitSignIn;

  /// No description provided for @authSubmitCreate.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authSubmitCreate;

  /// No description provided for @authSwitchToRegister.
  ///
  /// In en, this message translates to:
  /// **'Create a new account'**
  String get authSwitchToRegister;

  /// No description provided for @authSwitchToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get authSwitchToSignIn;

  /// No description provided for @authSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get authSignOut;

  /// No description provided for @authUsernamePasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your username and password.'**
  String get authUsernamePasswordRequired;

  /// No description provided for @authTotpRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter your 6-digit authenticator code.'**
  String get authTotpRequired;

  /// No description provided for @serverSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to your server'**
  String get serverSetupTitle;

  /// No description provided for @serverSetupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the address you open NeoAccess with in your browser.'**
  String get serverSetupSubtitle;

  /// No description provided for @serverAddress.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get serverAddress;

  /// No description provided for @serverConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get serverConnect;

  /// No description provided for @serverChange.
  ///
  /// In en, this message translates to:
  /// **'Change server'**
  String get serverChange;

  /// No description provided for @serverAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid address, for example https://access.example.com or 192.168.1.20:8090.'**
  String get serverAddressInvalid;

  /// No description provided for @serverNotNeoAccess.
  ///
  /// In en, this message translates to:
  /// **'{address} answered, but it is not a NeoAccess server.'**
  String serverNotNeoAccess(String address);

  /// No description provided for @serverConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to {address}. Check the address and that the server is running. If it does not use HTTPS, start the address with http://.'**
  String serverConnectFailed(String address);

  /// No description provided for @qrSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with QR code'**
  String get qrSignIn;

  /// No description provided for @qrSignInHint.
  ///
  /// In en, this message translates to:
  /// **'Scan with a signed-in device to approve this browser.'**
  String get qrSignInHint;

  /// No description provided for @qrRefreshesIn.
  ///
  /// In en, this message translates to:
  /// **'Refreshes in {seconds}s'**
  String qrRefreshesIn(String seconds);

  /// No description provided for @qrWaitingForCode.
  ///
  /// In en, this message translates to:
  /// **'Waiting for code…'**
  String get qrWaitingForCode;

  /// No description provided for @qrSignInNewCode.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get qrSignInNewCode;

  /// No description provided for @qrShowCode.
  ///
  /// In en, this message translates to:
  /// **'Show QR code'**
  String get qrShowCode;

  /// No description provided for @qrSignInDeclined.
  ///
  /// In en, this message translates to:
  /// **'QR sign-in request was declined.'**
  String get qrSignInDeclined;

  /// No description provided for @qrSignInScanned.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval on {device}…'**
  String qrSignInScanned(String device);

  /// No description provided for @qrApproveTitle.
  ///
  /// In en, this message translates to:
  /// **'Approve QR sign-in'**
  String get qrApproveTitle;

  /// No description provided for @qrApproveDescription.
  ///
  /// In en, this message translates to:
  /// **'Paste a NeoAccess QR sign-in link from another screen to approve it with your signed-in account.'**
  String get qrApproveDescription;

  /// No description provided for @qrApproveFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'QR sign-in link'**
  String get qrApproveFieldLabel;

  /// No description provided for @qrApproveFieldHint.
  ///
  /// In en, this message translates to:
  /// **'http://…/app/?qr_login=1&challenge=…&secret=…'**
  String get qrApproveFieldHint;

  /// No description provided for @qrApproveButton.
  ///
  /// In en, this message translates to:
  /// **'Approve sign-in'**
  String get qrApproveButton;

  /// No description provided for @qrApproveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Sign-in approved.'**
  String get qrApproveSuccess;

  /// No description provided for @qrApproveInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid QR sign-in link.'**
  String get qrApproveInvalid;

  /// No description provided for @hostsTitle.
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get hostsTitle;

  /// No description provided for @hostsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'SSH, VNC/ARD, Proxmox VE and IP-KVM targets in one place.'**
  String get hostsSubtitle;

  /// No description provided for @hostsAddServer.
  ///
  /// In en, this message translates to:
  /// **'Add server'**
  String get hostsAddServer;

  /// No description provided for @hostsNewGroup.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get hostsNewGroup;

  /// No description provided for @hostsGroupName.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get hostsGroupName;

  /// No description provided for @hostsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get hostsFilterAll;

  /// No description provided for @hostsFilterRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get hostsFilterRemote;

  /// No description provided for @hostsFilterPlatforms.
  ///
  /// In en, this message translates to:
  /// **'Platforms'**
  String get hostsFilterPlatforms;

  /// No description provided for @hostsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No servers yet'**
  String get hostsEmptyTitle;

  /// No description provided for @hostsEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Add your first SSH host, VNC desktop, Proxmox cluster or IP-KVM.'**
  String get hostsEmptyDescription;

  /// No description provided for @hostsNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No servers match your filter.'**
  String get hostsNoMatches;

  /// No description provided for @hostsDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete server?'**
  String get hostsDeleteConfirmTitle;

  /// No description provided for @hostsDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" from your inventory? Saved credentials for this host will also be deleted.'**
  String hostsDeleteConfirmBody(String name);

  /// No description provided for @hostsTestOk.
  ///
  /// In en, this message translates to:
  /// **'Reachable ({latency} ms)'**
  String hostsTestOk(int latency);

  /// No description provided for @hostsTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Unreachable'**
  String get hostsTestFailed;

  /// No description provided for @hostsAuthSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get hostsAuthSaved;

  /// No description provided for @hostsAuthNone.
  ///
  /// In en, this message translates to:
  /// **'Prompt'**
  String get hostsAuthNone;

  /// No description provided for @hostEditorAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add server'**
  String get hostEditorAddTitle;

  /// No description provided for @hostEditorEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit server'**
  String get hostEditorEditTitle;

  /// No description provided for @hostEditorSectionConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get hostEditorSectionConnection;

  /// No description provided for @hostEditorSectionAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get hostEditorSectionAuth;

  /// No description provided for @hostEditorSectionAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get hostEditorSectionAdvanced;

  /// No description provided for @hostEditorCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get hostEditorCategory;

  /// No description provided for @hostEditorCategoryRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote access'**
  String get hostEditorCategoryRemote;

  /// No description provided for @hostEditorCategoryPlatform.
  ///
  /// In en, this message translates to:
  /// **'Platform / Hypervisor'**
  String get hostEditorCategoryPlatform;

  /// No description provided for @hostEditorProtocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get hostEditorProtocol;

  /// No description provided for @hostEditorName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get hostEditorName;

  /// No description provided for @hostEditorHostname.
  ///
  /// In en, this message translates to:
  /// **'Hostname or IP'**
  String get hostEditorHostname;

  /// No description provided for @hostEditorPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get hostEditorPort;

  /// No description provided for @hostEditorGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get hostEditorGroup;

  /// No description provided for @hostEditorNoGroup.
  ///
  /// In en, this message translates to:
  /// **'No group'**
  String get hostEditorNoGroup;

  /// No description provided for @hostEditorAuthMethod.
  ///
  /// In en, this message translates to:
  /// **'Auth method'**
  String get hostEditorAuthMethod;

  /// No description provided for @hostEditorAuthPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get hostEditorAuthPassword;

  /// No description provided for @hostEditorAuthKey.
  ///
  /// In en, this message translates to:
  /// **'SSH private key'**
  String get hostEditorAuthKey;

  /// No description provided for @hostEditorAuthToken.
  ///
  /// In en, this message translates to:
  /// **'API token'**
  String get hostEditorAuthToken;

  /// No description provided for @hostEditorAuthNone.
  ///
  /// In en, this message translates to:
  /// **'None / Interactive'**
  String get hostEditorAuthNone;

  /// No description provided for @hostEditorUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get hostEditorUsername;

  /// No description provided for @hostEditorTokenId.
  ///
  /// In en, this message translates to:
  /// **'Token ID (e.g. root@pam!neoaccess)'**
  String get hostEditorTokenId;

  /// No description provided for @hostEditorSecretPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get hostEditorSecretPassword;

  /// No description provided for @hostEditorSecretKey.
  ///
  /// In en, this message translates to:
  /// **'Private key (PEM / OpenSSH)'**
  String get hostEditorSecretKey;

  /// No description provided for @hostEditorSecretToken.
  ///
  /// In en, this message translates to:
  /// **'API token secret'**
  String get hostEditorSecretToken;

  /// No description provided for @hostEditorSecretKeepHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to keep saved secret'**
  String get hostEditorSecretKeepHint;

  /// No description provided for @hostEditorPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Key passphrase (optional)'**
  String get hostEditorPassphrase;

  /// No description provided for @hostEditorTags.
  ///
  /// In en, this message translates to:
  /// **'Tags (comma-separated)'**
  String get hostEditorTags;

  /// No description provided for @hostEditorNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get hostEditorNotes;

  /// No description provided for @hostEditorScheme.
  ///
  /// In en, this message translates to:
  /// **'Scheme'**
  String get hostEditorScheme;

  /// No description provided for @hostEditorTlsVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify TLS certificate'**
  String get hostEditorTlsVerify;

  /// No description provided for @hostEditorKeepalive.
  ///
  /// In en, this message translates to:
  /// **'Keepalive interval (seconds)'**
  String get hostEditorKeepalive;

  /// No description provided for @hostEditorTimeout.
  ///
  /// In en, this message translates to:
  /// **'Connect timeout (seconds)'**
  String get hostEditorTimeout;

  /// No description provided for @hostEditorStartupCmd.
  ///
  /// In en, this message translates to:
  /// **'Startup command (optional)'**
  String get hostEditorStartupCmd;

  /// No description provided for @hostEditorTestConnection.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get hostEditorTestConnection;

  /// No description provided for @hostEditorValidationRequired.
  ///
  /// In en, this message translates to:
  /// **'Name and hostname are required.'**
  String get hostEditorValidationRequired;

  /// No description provided for @consoleTitle.
  ///
  /// In en, this message translates to:
  /// **'Console'**
  String get consoleTitle;

  /// No description provided for @consoleEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No active sessions'**
  String get consoleEmptyTitle;

  /// No description provided for @consoleEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Pick a server to open an interactive SSH terminal, VNC/ARD desktop or Proxmox view.'**
  String get consoleEmptyDescription;

  /// No description provided for @consoleFocusMode.
  ///
  /// In en, this message translates to:
  /// **'Focus mode'**
  String get consoleFocusMode;

  /// No description provided for @consoleExitFocusMode.
  ///
  /// In en, this message translates to:
  /// **'Exit focus'**
  String get consoleExitFocusMode;

  /// No description provided for @consoleQuickOpen.
  ///
  /// In en, this message translates to:
  /// **'Open server'**
  String get consoleQuickOpen;

  /// No description provided for @consoleConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get consoleConnecting;

  /// No description provided for @consoleConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get consoleConnected;

  /// No description provided for @consoleDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get consoleDisconnected;

  /// No description provided for @consoleConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to the server'**
  String get consoleConnectFailed;

  /// No description provided for @consoleReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get consoleReconnect;

  /// No description provided for @consoleCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy selection'**
  String get consoleCopy;

  /// No description provided for @consolePaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get consolePaste;

  /// No description provided for @consoleKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Show keyboard'**
  String get consoleKeyboard;

  /// No description provided for @consoleScrollUp.
  ///
  /// In en, this message translates to:
  /// **'Scroll up'**
  String get consoleScrollUp;

  /// No description provided for @consoleScrollDown.
  ///
  /// In en, this message translates to:
  /// **'Scroll down'**
  String get consoleScrollDown;

  /// No description provided for @consoleQuality.
  ///
  /// In en, this message translates to:
  /// **'Image quality'**
  String get consoleQuality;

  /// No description provided for @consoleQualityAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get consoleQualityAuto;

  /// No description provided for @consoleQualityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get consoleQualityHigh;

  /// No description provided for @consoleQualityMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get consoleQualityMedium;

  /// No description provided for @consoleQualityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get consoleQualityLow;

  /// No description provided for @consoleRunSnippet.
  ///
  /// In en, this message translates to:
  /// **'Run snippet'**
  String get consoleRunSnippet;

  /// No description provided for @consoleProxmoxResources.
  ///
  /// In en, this message translates to:
  /// **'Cluster resources'**
  String get consoleProxmoxResources;

  /// No description provided for @consoleProxmoxLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading Proxmox resources…'**
  String get consoleProxmoxLoading;

  /// No description provided for @consoleProxmoxEmpty.
  ///
  /// In en, this message translates to:
  /// **'No nodes, VMs or containers found.'**
  String get consoleProxmoxEmpty;

  /// No description provided for @consoleProxmoxStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get consoleProxmoxStart;

  /// No description provided for @consoleProxmoxShutdown.
  ///
  /// In en, this message translates to:
  /// **'Shutdown'**
  String get consoleProxmoxShutdown;

  /// No description provided for @consoleProxmoxReboot.
  ///
  /// In en, this message translates to:
  /// **'Reboot'**
  String get consoleProxmoxReboot;

  /// No description provided for @consoleProxmoxStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get consoleProxmoxStop;

  /// No description provided for @consoleProxmoxActionSent.
  ///
  /// In en, this message translates to:
  /// **'Action \"{action}\" sent to {target}.'**
  String consoleProxmoxActionSent(String action, String target);

  /// No description provided for @consoleJetKvmHint.
  ///
  /// In en, this message translates to:
  /// **'Open JetKVM web interface in a new tab or configure an external URL.'**
  String get consoleJetKvmHint;

  /// No description provided for @consoleOpenExternal.
  ///
  /// In en, this message translates to:
  /// **'Open web UI'**
  String get consoleOpenExternal;

  /// No description provided for @snippetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Snippets'**
  String get snippetsTitle;

  /// No description provided for @snippetsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reusable commands for instant execution on any SSH host.'**
  String get snippetsSubtitle;

  /// No description provided for @snippetsAdd.
  ///
  /// In en, this message translates to:
  /// **'New snippet'**
  String get snippetsAdd;

  /// No description provided for @snippetsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit snippet'**
  String get snippetsEdit;

  /// No description provided for @snippetsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No snippets yet'**
  String get snippetsEmptyTitle;

  /// No description provided for @snippetsEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Save frequently used shell commands to run them with one click.'**
  String get snippetsEmptyDescription;

  /// No description provided for @snippetsRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get snippetsRun;

  /// No description provided for @snippetsSendToConsole.
  ///
  /// In en, this message translates to:
  /// **'Send to console'**
  String get snippetsSendToConsole;

  /// No description provided for @snippetsSelectHost.
  ///
  /// In en, this message translates to:
  /// **'Run on server'**
  String get snippetsSelectHost;

  /// No description provided for @snippetsNoSshHosts.
  ///
  /// In en, this message translates to:
  /// **'Add an SSH server first to run snippets.'**
  String get snippetsNoSshHosts;

  /// No description provided for @snippetsName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get snippetsName;

  /// No description provided for @snippetsDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get snippetsDescription;

  /// No description provided for @snippetsCommand.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get snippetsCommand;

  /// No description provided for @snippetsTags.
  ///
  /// In en, this message translates to:
  /// **'Tags (comma-separated)'**
  String get snippetsTags;

  /// No description provided for @snippetsRunning.
  ///
  /// In en, this message translates to:
  /// **'Running…'**
  String get snippetsRunning;

  /// No description provided for @snippetsExitCode.
  ///
  /// In en, this message translates to:
  /// **'Exit {code}'**
  String snippetsExitCode(int code);

  /// No description provided for @snippetsNoOutput.
  ///
  /// In en, this message translates to:
  /// **'(no output)'**
  String get snippetsNoOutput;

  /// No description provided for @adminTitle.
  ///
  /// In en, this message translates to:
  /// **'Administration'**
  String get adminTitle;

  /// No description provided for @adminSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Instance overview, user accounts, registration and audit log.'**
  String get adminSubtitle;

  /// No description provided for @adminNavOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get adminNavOverview;

  /// No description provided for @adminNavUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get adminNavUsers;

  /// No description provided for @adminNavAudit.
  ///
  /// In en, this message translates to:
  /// **'Audit log'**
  String get adminNavAudit;

  /// No description provided for @adminNavSettings.
  ///
  /// In en, this message translates to:
  /// **'Instance'**
  String get adminNavSettings;

  /// No description provided for @adminMetricUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get adminMetricUsers;

  /// No description provided for @adminMetricServers.
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get adminMetricServers;

  /// No description provided for @adminMetricActiveSessions.
  ///
  /// In en, this message translates to:
  /// **'Active sessions'**
  String get adminMetricActiveSessions;

  /// No description provided for @adminMetricVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get adminMetricVersion;

  /// No description provided for @adminAddUser.
  ///
  /// In en, this message translates to:
  /// **'Add user'**
  String get adminAddUser;

  /// No description provided for @adminRoleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get adminRoleAdmin;

  /// No description provided for @adminRoleUser.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get adminRoleUser;

  /// No description provided for @adminToggleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin privileges'**
  String get adminToggleAdmin;

  /// No description provided for @adminToggleDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable account'**
  String get adminToggleDisable;

  /// No description provided for @adminToggleEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable account'**
  String get adminToggleEnable;

  /// No description provided for @adminDeleteUser.
  ///
  /// In en, this message translates to:
  /// **'Delete user'**
  String get adminDeleteUser;

  /// No description provided for @adminAllowRegistration.
  ///
  /// In en, this message translates to:
  /// **'Allow self-registration'**
  String get adminAllowRegistration;

  /// No description provided for @adminAllowRegistrationDesc.
  ///
  /// In en, this message translates to:
  /// **'Let new users create accounts on the sign-in screen.'**
  String get adminAllowRegistrationDesc;

  /// No description provided for @adminAuditEmpty.
  ///
  /// In en, this message translates to:
  /// **'No audit entries recorded yet.'**
  String get adminAuditEmpty;

  /// No description provided for @adminMakeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Grant admin'**
  String get adminMakeAdmin;

  /// No description provided for @settingsScopeAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsScopeAccount;

  /// No description provided for @settingsScopeApp.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get settingsScopeApp;

  /// No description provided for @settingsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search all settings'**
  String get settingsSearchHint;

  /// No description provided for @settingsPageProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get settingsPageProfile;

  /// No description provided for @settingsPageProfileDescription.
  ///
  /// In en, this message translates to:
  /// **'Your username, email, role and signing out.'**
  String get settingsPageProfileDescription;

  /// No description provided for @settingsPageSecurity.
  ///
  /// In en, this message translates to:
  /// **'Sign-in & security'**
  String get settingsPageSecurity;

  /// No description provided for @settingsPageSecurityDescription.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication and QR sign-in approval.'**
  String get settingsPageSecurityDescription;

  /// No description provided for @settingsPageGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsPageGeneral;

  /// No description provided for @settingsPageGeneralDescription.
  ///
  /// In en, this message translates to:
  /// **'Appearance and language for this browser.'**
  String get settingsPageGeneralDescription;

  /// No description provided for @settingsPageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsPageSystem;

  /// No description provided for @settingsPageSystemDescription.
  ///
  /// In en, this message translates to:
  /// **'Server version, active workspace stats and connection details.'**
  String get settingsPageSystemDescription;

  /// No description provided for @settingsProfileRole.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get settingsProfileRole;

  /// No description provided for @settingsProfileCreated.
  ///
  /// In en, this message translates to:
  /// **'Member since'**
  String get settingsProfileCreated;

  /// No description provided for @settingsProfileSignOutDesc.
  ///
  /// In en, this message translates to:
  /// **'End your current session in this browser.'**
  String get settingsProfileSignOutDesc;

  /// No description provided for @settings2faTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication (TOTP)'**
  String get settings2faTitle;

  /// No description provided for @settings2faEnabledDesc.
  ///
  /// In en, this message translates to:
  /// **'Your account is protected with an authenticator app.'**
  String get settings2faEnabledDesc;

  /// No description provided for @settings2faDisabledDesc.
  ///
  /// In en, this message translates to:
  /// **'Add a second step with an authenticator app like 1Password, Authy or Google Authenticator.'**
  String get settings2faDisabledDesc;

  /// No description provided for @settings2faEnableButton.
  ///
  /// In en, this message translates to:
  /// **'Enable 2FA'**
  String get settings2faEnableButton;

  /// No description provided for @settings2faStartSetup.
  ///
  /// In en, this message translates to:
  /// **'Start setup'**
  String get settings2faStartSetup;

  /// No description provided for @settings2faDisableButton.
  ///
  /// In en, this message translates to:
  /// **'Disable 2FA'**
  String get settings2faDisableButton;

  /// No description provided for @settings2faScanHint.
  ///
  /// In en, this message translates to:
  /// **'Scan this QR code with your authenticator app or enter the secret manually:'**
  String get settings2faScanHint;

  /// No description provided for @settings2faCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Authenticator code'**
  String get settings2faCodeLabel;

  /// No description provided for @settings2faConfirmEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable 2FA'**
  String get settings2faConfirmEnable;

  /// No description provided for @settingsCurrentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get settingsCurrentPassword;

  /// No description provided for @settings2faDisablePasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get settings2faDisablePasswordLabel;

  /// No description provided for @settings2faEnabledSuccess.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication enabled.'**
  String get settings2faEnabledSuccess;

  /// No description provided for @settings2faDisabledSuccess.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication disabled.'**
  String get settings2faDisabledSuccess;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsAppearanceDesc.
  ///
  /// In en, this message translates to:
  /// **'Choose how NeoAccess looks on this device.'**
  String get settingsAppearanceDesc;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageDesc.
  ///
  /// In en, this message translates to:
  /// **'Choose the display language for NeoAccess.'**
  String get settingsLanguageDesc;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsLanguageEnglish;

  /// No description provided for @settingsLanguageGerman.
  ///
  /// In en, this message translates to:
  /// **'Deutsch'**
  String get settingsLanguageGerman;

  /// No description provided for @settingsSystemServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get settingsSystemServer;

  /// No description provided for @settingsSystemVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsSystemVersion;

  /// No description provided for @settingsSystemServersCount.
  ///
  /// In en, this message translates to:
  /// **'Saved servers'**
  String get settingsSystemServersCount;

  /// No description provided for @settingsSystemOpenSessions.
  ///
  /// In en, this message translates to:
  /// **'Open sessions'**
  String get settingsSystemOpenSessions;

  /// No description provided for @settingsUsernameDesc.
  ///
  /// In en, this message translates to:
  /// **'Used to sign in to this server.'**
  String get settingsUsernameDesc;

  /// No description provided for @settingsThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get settingsThisDevice;

  /// No description provided for @settingsFestiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Festive themes'**
  String get settingsFestiveTitle;

  /// No description provided for @settingsFestiveDesc.
  ///
  /// In en, this message translates to:
  /// **'Show subtle seasonal effects like winter snow.'**
  String get settingsFestiveDesc;

  /// No description provided for @settingsQrTitle.
  ///
  /// In en, this message translates to:
  /// **'QR sign-in'**
  String get settingsQrTitle;

  /// No description provided for @settingsScanLoginQr.
  ///
  /// In en, this message translates to:
  /// **'Scan login QR'**
  String get settingsScanLoginQr;

  /// No description provided for @settingsScanLoginQrDesc.
  ///
  /// In en, this message translates to:
  /// **'Scan QR login requests from signed-out devices and approve them from this session.'**
  String get settingsScanLoginQrDesc;

  /// No description provided for @settingsQrCameraTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get settingsQrCameraTitle;

  /// No description provided for @settingsQrCameraHint.
  ///
  /// In en, this message translates to:
  /// **'Point your camera at the QR code on the other screen.'**
  String get settingsQrCameraHint;

  /// No description provided for @settingsQrCameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Camera QR scanning is unavailable in this browser. Scan the code with your phone camera while signed in to approve.'**
  String get settingsQrCameraUnavailable;

  /// No description provided for @settingsQrApproveDeviceTitle.
  ///
  /// In en, this message translates to:
  /// **'Approve sign-in?'**
  String get settingsQrApproveDeviceTitle;

  /// No description provided for @settingsQrApproveDeviceDesc.
  ///
  /// In en, this message translates to:
  /// **'Allow this device to sign in to your account?'**
  String get settingsQrApproveDeviceDesc;

  /// No description provided for @settingsQrDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get settingsQrDecline;

  /// No description provided for @hostEditorIgnoreTls.
  ///
  /// In en, this message translates to:
  /// **'Ignore self-signed TLS certificate'**
  String get hostEditorIgnoreTls;

  /// No description provided for @hostEditorIgnoreTlsDesc.
  ///
  /// In en, this message translates to:
  /// **'Recommended for homelab Proxmox VE nodes with self-signed certificates.'**
  String get hostEditorIgnoreTlsDesc;

  /// No description provided for @hostEditorSshPort.
  ///
  /// In en, this message translates to:
  /// **'SSH port'**
  String get hostEditorSshPort;

  /// No description provided for @hostEditorSshUser.
  ///
  /// In en, this message translates to:
  /// **'SSH user (optional)'**
  String get hostEditorSshUser;

  /// No description provided for @proxmoxIgnoreTlsRetry.
  ///
  /// In en, this message translates to:
  /// **'Ignore TLS certificate & retry'**
  String get proxmoxIgnoreTlsRetry;

  /// No description provided for @proxmoxOpenSsh.
  ///
  /// In en, this message translates to:
  /// **'SSH'**
  String get proxmoxOpenSsh;

  /// No description provided for @hostsUngrouped.
  ///
  /// In en, this message translates to:
  /// **'Ungrouped'**
  String get hostsUngrouped;

  /// No description provided for @hostsSortName.
  ///
  /// In en, this message translates to:
  /// **'Name (A–Z)'**
  String get hostsSortName;

  /// No description provided for @hostsSortProtocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get hostsSortProtocol;

  /// No description provided for @hostsServerStats.
  ///
  /// In en, this message translates to:
  /// **'Server stats'**
  String get hostsServerStats;

  /// No description provided for @statsLoading.
  ///
  /// In en, this message translates to:
  /// **'Collecting live server stats…'**
  String get statsLoading;

  /// No description provided for @statsCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get statsCpu;

  /// No description provided for @statsMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get statsMemory;

  /// No description provided for @statsDisk.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get statsDisk;

  /// No description provided for @statsUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime'**
  String get statsUptime;

  /// No description provided for @statsLoad.
  ///
  /// In en, this message translates to:
  /// **'Load average'**
  String get statsLoad;

  /// No description provided for @statsGuests.
  ///
  /// In en, this message translates to:
  /// **'VMs & LXC'**
  String get statsGuests;

  /// No description provided for @statsCores.
  ///
  /// In en, this message translates to:
  /// **'{count} cores'**
  String statsCores(int count);

  /// No description provided for @statsGuestsActive.
  ///
  /// In en, this message translates to:
  /// **'{running} / {total} running'**
  String statsGuestsActive(int running, int total);

  /// No description provided for @statsTcpOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'Host is reachable. Live CPU, memory and storage telemetry is available for SSH and Proxmox VE hosts.'**
  String get statsTcpOnlyNote;

  /// No description provided for @navExtensions.
  ///
  /// In en, this message translates to:
  /// **'Extensions'**
  String get navExtensions;

  /// No description provided for @extensionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Extensions'**
  String get extensionsTitle;

  /// No description provided for @extensionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Modular plugins that extend NeoAccess with session recording, automation and integrations.'**
  String get extensionsSubtitle;

  /// No description provided for @extensionsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get extensionsFilterAll;

  /// No description provided for @extensionsFilterEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get extensionsFilterEnabled;

  /// No description provided for @extensionsFilterAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get extensionsFilterAvailable;

  /// No description provided for @extensionsConfigure.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get extensionsConfigure;

  /// No description provided for @extensionsOpenRecordings.
  ///
  /// In en, this message translates to:
  /// **'Recordings'**
  String get extensionsOpenRecordings;

  /// No description provided for @extensionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No extensions match your filter.'**
  String get extensionsEmpty;

  /// No description provided for @recordingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Session Recordings'**
  String get recordingsTitle;

  /// No description provided for @recordingsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recordings captured yet. Enable Session Recorder and open an SSH or VNC session.'**
  String get recordingsEmpty;

  /// No description provided for @recordingsPlay.
  ///
  /// In en, this message translates to:
  /// **'Replay'**
  String get recordingsPlay;

  /// No description provided for @recordingsPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get recordingsPause;

  /// No description provided for @recordingsRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get recordingsRestart;

  /// No description provided for @hostsWakeButton.
  ///
  /// In en, this message translates to:
  /// **'Wake'**
  String get hostsWakeButton;

  /// No description provided for @hostsWakeSent.
  ///
  /// In en, this message translates to:
  /// **'Wake-on-LAN packet sent to {name}.'**
  String hostsWakeSent(String name);

  /// No description provided for @paletteHint.
  ///
  /// In en, this message translates to:
  /// **'Jump to a server, snippet or page…'**
  String get paletteHint;

  /// No description provided for @paletteEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching results.'**
  String get paletteEmpty;

  /// No description provided for @updatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Server updates'**
  String get updatesTitle;

  /// No description provided for @updatesHint.
  ///
  /// In en, this message translates to:
  /// **'Check GitHub Releases for new NeoAccess server versions or switch release channels.'**
  String get updatesHint;

  /// No description provided for @updateChannel.
  ///
  /// In en, this message translates to:
  /// **'Release channel'**
  String get updateChannel;

  /// No description provided for @updateChannelHint.
  ///
  /// In en, this message translates to:
  /// **'Stable follows official releases; Beta includes preview builds.'**
  String get updateChannelHint;

  /// No description provided for @channelStable.
  ///
  /// In en, this message translates to:
  /// **'Stable'**
  String get channelStable;

  /// No description provided for @channelBeta.
  ///
  /// In en, this message translates to:
  /// **'Beta'**
  String get channelBeta;

  /// No description provided for @updateCheckNow.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get updateCheckNow;

  /// No description provided for @updateNeverChecked.
  ///
  /// In en, this message translates to:
  /// **'Not checked yet'**
  String get updateNeverChecked;

  /// No description provided for @lastChecked.
  ///
  /// In en, this message translates to:
  /// **'Last checked {ago}'**
  String lastChecked(String ago);

  /// No description provided for @updateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get updateUpToDate;

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach GitHub Releases. Try again later.'**
  String get updateCheckFailed;

  /// No description provided for @updateDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get updateDetails;

  /// No description provided for @updateContainerTitle.
  ///
  /// In en, this message translates to:
  /// **'Managed by container image'**
  String get updateContainerTitle;

  /// No description provided for @updateContainerHint.
  ///
  /// In en, this message translates to:
  /// **'Pull the latest ghcr.io/neolabs-systems/neoaccess image and recreate the container to update.'**
  String get updateContainerHint;

  /// No description provided for @updateNotGitTitle.
  ///
  /// In en, this message translates to:
  /// **'Manual update required'**
  String get updateNotGitTitle;

  /// No description provided for @updateNotGitHint.
  ///
  /// In en, this message translates to:
  /// **'Download the latest NeoAccess binary from the Download Centre or GitHub Releases.'**
  String get updateNotGitHint;

  /// No description provided for @updateReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateReadyTitle;

  /// No description provided for @updateReadySubtitle.
  ///
  /// In en, this message translates to:
  /// **'A newer NeoAccess release is ready to install.'**
  String get updateReadySubtitle;

  /// No description provided for @updateWhatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get updateWhatsNew;

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// No description provided for @updateConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Update NeoAccess now?'**
  String get updateConfirmTitle;

  /// No description provided for @updateConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'The server binary will be replaced and NeoAccess will briefly restart.'**
  String get updateConfirmMessage;

  /// No description provided for @updatingTitle.
  ///
  /// In en, this message translates to:
  /// **'Updating NeoAccess…'**
  String get updatingTitle;

  /// No description provided for @updatingToTitle.
  ///
  /// In en, this message translates to:
  /// **'Updating to {version}…'**
  String updatingToTitle(String version);

  /// No description provided for @updateReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the server to come back…'**
  String get updateReconnecting;

  /// No description provided for @updateHandsOff.
  ///
  /// In en, this message translates to:
  /// **'You can keep this tab open — it will reconnect automatically.'**
  String get updateHandsOff;

  /// No description provided for @updateDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Update complete'**
  String get updateDoneTitle;

  /// No description provided for @updateDoneReloading.
  ///
  /// In en, this message translates to:
  /// **'NeoAccess has been updated. Reloading…'**
  String get updateDoneReloading;

  /// No description provided for @updateReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get updateReload;

  /// No description provided for @updateFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Update failed'**
  String get updateFailedTitle;

  /// No description provided for @updateRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get updateRetry;

  /// No description provided for @timeJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get timeJustNow;

  /// No description provided for @timeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}m ago'**
  String timeMinutesAgo(int count);

  /// No description provided for @timeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String timeHoursAgo(int count);

  /// No description provided for @timeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}d ago'**
  String timeDaysAgo(int count);

  /// No description provided for @settingsDisplayName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get settingsDisplayName;

  /// No description provided for @settingsDisplayNameDesc.
  ///
  /// In en, this message translates to:
  /// **'Shown in the sidebar. Leave blank to use your username.'**
  String get settingsDisplayNameDesc;

  /// No description provided for @settingsDisplayNameSaved.
  ///
  /// In en, this message translates to:
  /// **'Display name saved.'**
  String get settingsDisplayNameSaved;

  /// No description provided for @settingsEmailCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current email: {email}'**
  String settingsEmailCurrent(String email);

  /// No description provided for @settingsEmailNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get settingsEmailNotSet;

  /// No description provided for @settingsEmailPasswordHelp.
  ///
  /// In en, this message translates to:
  /// **'Required to add or change your account email.'**
  String get settingsEmailPasswordHelp;

  /// No description provided for @settings2faOrRecoveryCode.
  ///
  /// In en, this message translates to:
  /// **'2FA or recovery code'**
  String get settings2faOrRecoveryCode;

  /// No description provided for @settingsSaveEmail.
  ///
  /// In en, this message translates to:
  /// **'Save email'**
  String get settingsSaveEmail;

  /// No description provided for @settingsEmailSaved.
  ///
  /// In en, this message translates to:
  /// **'Email address updated.'**
  String get settingsEmailSaved;

  /// No description provided for @settingsYourData.
  ///
  /// In en, this message translates to:
  /// **'Your data'**
  String get settingsYourData;

  /// No description provided for @settingsExportMyData.
  ///
  /// In en, this message translates to:
  /// **'Export my data'**
  String get settingsExportMyData;

  /// No description provided for @settingsExportDesc.
  ///
  /// In en, this message translates to:
  /// **'Download a JSON copy of your profile, server configs, and snippets (without secrets).'**
  String get settingsExportDesc;

  /// No description provided for @settingsExportButton.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get settingsExportButton;

  /// No description provided for @settingsExportedToast.
  ///
  /// In en, this message translates to:
  /// **'Account export downloaded.'**
  String get settingsExportedToast;

  /// No description provided for @settingsDeleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get settingsDeleteAccount;

  /// No description provided for @settingsDeleteAccountDesc.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete your account, servers, snippets, and recordings.'**
  String get settingsDeleteAccountDesc;

  /// No description provided for @settingsDeleteAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete account permanently'**
  String get settingsDeleteAccountTitle;

  /// No description provided for @settingsDeleteAccountMessage.
  ///
  /// In en, this message translates to:
  /// **'This permanently erases all of your data and cannot be undone. Type your username to confirm.'**
  String get settingsDeleteAccountMessage;

  /// No description provided for @settingsDeleteAdminBlocked.
  ///
  /// In en, this message translates to:
  /// **'Administrator accounts cannot be deleted while you are the only admin.'**
  String get settingsDeleteAdminBlocked;

  /// No description provided for @settingsTypeToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Type \"{phrase}\" to confirm'**
  String settingsTypeToConfirm(String phrase);

  /// No description provided for @settingsPasswordSection.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get settingsPasswordSection;

  /// No description provided for @settingsNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get settingsNewPassword;

  /// No description provided for @settingsConfirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get settingsConfirmNewPassword;

  /// No description provided for @settingsChangePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get settingsChangePassword;

  /// No description provided for @settingsPasswordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password updated. Other sessions have been signed out.'**
  String get settingsPasswordChanged;

  /// No description provided for @settingsPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'The new passwords do not match.'**
  String get settingsPasswordMismatch;

  /// No description provided for @settingsPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters.'**
  String get settingsPasswordTooShort;

  /// No description provided for @settingsActiveSessions.
  ///
  /// In en, this message translates to:
  /// **'Active sessions'**
  String get settingsActiveSessions;

  /// No description provided for @settingsActiveSessionsDesc.
  ///
  /// In en, this message translates to:
  /// **'Devices currently signed in to your NeoAccess account.'**
  String get settingsActiveSessionsDesc;

  /// No description provided for @settingsSessionRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get settingsSessionRevoke;

  /// No description provided for @settingsSessionSignOutAll.
  ///
  /// In en, this message translates to:
  /// **'Sign out everywhere'**
  String get settingsSessionSignOutAll;

  /// No description provided for @settingsSessionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No active sessions found.'**
  String get settingsSessionEmpty;

  /// No description provided for @settingsSessionLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last seen {ago}'**
  String settingsSessionLastSeen(String ago);

  /// No description provided for @snippetsDefaultServer.
  ///
  /// In en, this message translates to:
  /// **'Default server'**
  String get snippetsDefaultServer;

  /// No description provided for @snippetsAskWhenRunning.
  ///
  /// In en, this message translates to:
  /// **'Ask when running'**
  String get snippetsAskWhenRunning;

  /// No description provided for @snippetsRunOnAnotherServer.
  ///
  /// In en, this message translates to:
  /// **'Run on another server…'**
  String get snippetsRunOnAnotherServer;

  /// No description provided for @snippetsRunAgain.
  ///
  /// In en, this message translates to:
  /// **'Run again'**
  String get snippetsRunAgain;

  /// No description provided for @settingsPageConnectedApps.
  ///
  /// In en, this message translates to:
  /// **'Connected apps & API'**
  String get settingsPageConnectedApps;

  /// No description provided for @settingsPageConnectedAppsDesc.
  ///
  /// In en, this message translates to:
  /// **'OAuth 2.0 apps, external agents, and scoped API keys.'**
  String get settingsPageConnectedAppsDesc;

  /// No description provided for @settingsPageAi.
  ///
  /// In en, this message translates to:
  /// **'AI'**
  String get settingsPageAi;

  /// No description provided for @settingsPageAiDesc.
  ///
  /// In en, this message translates to:
  /// **'AI assistant, model selection, and NeoRouter.'**
  String get settingsPageAiDesc;

  /// No description provided for @adminTabProviders.
  ///
  /// In en, this message translates to:
  /// **'Providers'**
  String get adminTabProviders;

  /// No description provided for @aiAdminTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant'**
  String get aiAdminTitle;

  /// No description provided for @aiAdminDescription.
  ///
  /// In en, this message translates to:
  /// **'Control whether accounts on this NeoAccess server can opt into the AI Assistant.'**
  String get aiAdminDescription;

  /// No description provided for @aiAdminEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable AI Assistant'**
  String get aiAdminEnable;

  /// No description provided for @aiAdminEnableDescription.
  ///
  /// In en, this message translates to:
  /// **'Each account still turns it on for itself under Settings › AI.'**
  String get aiAdminEnableDescription;

  /// No description provided for @aiAdminDefaultModel.
  ///
  /// In en, this message translates to:
  /// **'Default model'**
  String get aiAdminDefaultModel;

  /// No description provided for @aiAdminDefaultModelDescription.
  ///
  /// In en, this message translates to:
  /// **'Used for accounts that have not picked a model.'**
  String get aiAdminDefaultModelDescription;

  /// No description provided for @aiAdminSaved.
  ///
  /// In en, this message translates to:
  /// **'AI settings saved'**
  String get aiAdminSaved;

  /// No description provided for @aiDisabledTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant is turned off'**
  String get aiDisabledTitle;

  /// No description provided for @aiDisabledAdminDesc.
  ///
  /// In en, this message translates to:
  /// **'Enable the AI Assistant and connect NeoRouter under Admin › Providers to make it available for accounts.'**
  String get aiDisabledAdminDesc;

  /// No description provided for @aiDisabledUserDesc.
  ///
  /// In en, this message translates to:
  /// **'An administrator has not enabled the AI Assistant on this server yet.'**
  String get aiDisabledUserDesc;

  /// No description provided for @aiOpenAdminProviders.
  ///
  /// In en, this message translates to:
  /// **'Open Admin › Providers'**
  String get aiOpenAdminProviders;

  /// No description provided for @aiUserDescription.
  ///
  /// In en, this message translates to:
  /// **'Adds a NeoAgent-style assistant button in the bottom-right corner that can inspect and manage your servers, run SSH commands with your approval, and create snippets.'**
  String get aiUserDescription;

  /// No description provided for @aiUserEnableDesc.
  ///
  /// In en, this message translates to:
  /// **'Show the AI Assistant launcher on this account.'**
  String get aiUserEnableDesc;

  /// No description provided for @aiUserConnectHint.
  ///
  /// In en, this message translates to:
  /// **'Connect NeoRouter (in Admin › Providers or below) to start chatting.'**
  String get aiUserConnectHint;

  /// No description provided for @aiUserEnabledToast.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant enabled'**
  String get aiUserEnabledToast;

  /// No description provided for @aiUserDisabledToast.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant disabled'**
  String get aiUserDisabledToast;

  /// No description provided for @aiModelLabel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get aiModelLabel;

  /// No description provided for @aiModelDescription.
  ///
  /// In en, this message translates to:
  /// **'Model used for assistant replies and tool calls.'**
  String get aiModelDescription;

  /// No description provided for @aiModelUpdatedToast.
  ///
  /// In en, this message translates to:
  /// **'Model updated'**
  String get aiModelUpdatedToast;

  /// No description provided for @aiNeoRouterServerTitle.
  ///
  /// In en, this message translates to:
  /// **'NeoRouter'**
  String get aiNeoRouterServerTitle;

  /// No description provided for @aiNeoRouterServerDesc.
  ///
  /// In en, this message translates to:
  /// **'Connect your NeoRouter once and every account here can use it for the AI Assistant.'**
  String get aiNeoRouterServerDesc;

  /// No description provided for @aiNeoRouterUserTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal NeoRouter'**
  String get aiNeoRouterUserTitle;

  /// No description provided for @aiNeoRouterUserDesc.
  ///
  /// In en, this message translates to:
  /// **'Use your own NeoRouter instance for the AI Assistant.'**
  String get aiNeoRouterUserDesc;

  /// No description provided for @aiNeoRouterServerInUse.
  ///
  /// In en, this message translates to:
  /// **'This server already uses a NeoRouter for everyone. Connect your own to override it.'**
  String get aiNeoRouterServerInUse;

  /// No description provided for @aiNeoRouterNotSetUp.
  ///
  /// In en, this message translates to:
  /// **'Not set up'**
  String get aiNeoRouterNotSetUp;

  /// No description provided for @aiNeoRouterConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get aiNeoRouterConnected;

  /// No description provided for @aiNeoRouterConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get aiNeoRouterConnect;

  /// No description provided for @aiNeoRouterReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get aiNeoRouterReconnect;

  /// No description provided for @aiNeoRouterDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get aiNeoRouterDisconnect;

  /// No description provided for @aiNeoRouterChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking NeoRouter connection…'**
  String get aiNeoRouterChecking;

  /// No description provided for @aiNeoRouterWaiting.
  ///
  /// In en, this message translates to:
  /// **'Approve NeoAccess in NeoRouter · Code: {code}'**
  String aiNeoRouterWaiting(String code);

  /// No description provided for @aiNeoRouterOpenAgain.
  ///
  /// In en, this message translates to:
  /// **'Open again'**
  String get aiNeoRouterOpenAgain;

  /// No description provided for @aiNeoRouterLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Approval link copied to clipboard'**
  String get aiNeoRouterLinkCopied;

  /// No description provided for @aiNeoRouterConnectedToast.
  ///
  /// In en, this message translates to:
  /// **'NeoRouter connected'**
  String get aiNeoRouterConnectedToast;

  /// No description provided for @aiNeoRouterDisconnectedToast.
  ///
  /// In en, this message translates to:
  /// **'NeoRouter disconnected'**
  String get aiNeoRouterDisconnectedToast;

  /// No description provided for @aiNeoRouterDisconnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect NeoRouter?'**
  String get aiNeoRouterDisconnectTitle;

  /// No description provided for @aiNeoRouterDisconnectServerBody.
  ///
  /// In en, this message translates to:
  /// **'NeoAccess stops using the server-wide NeoRouter. Accounts without a personal NeoRouter will lose AI access.'**
  String get aiNeoRouterDisconnectServerBody;

  /// No description provided for @aiNeoRouterDisconnectUserBody.
  ///
  /// In en, this message translates to:
  /// **'Disconnects your personal NeoRouter and falls back to the server default if available.'**
  String get aiNeoRouterDisconnectUserBody;

  /// No description provided for @aiNeoRouterConnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect NeoRouter'**
  String get aiNeoRouterConnectTitle;

  /// No description provided for @aiNeoRouterConnectBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the address of your NeoRouter instance to sign in with one click, or supply an API key directly.'**
  String get aiNeoRouterConnectBody;

  /// No description provided for @aiNeoRouterAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'NeoRouter address'**
  String get aiNeoRouterAddressLabel;

  /// No description provided for @aiNeoRouterManualKey.
  ///
  /// In en, this message translates to:
  /// **'Use API key directly'**
  String get aiNeoRouterManualKey;

  /// No description provided for @aiNeoRouterManualKeyDesc.
  ///
  /// In en, this message translates to:
  /// **'Skip browser OAuth sign-in'**
  String get aiNeoRouterManualKeyDesc;

  /// No description provided for @aiNeoRouterApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get aiNeoRouterApiKeyLabel;

  /// No description provided for @aiNeoRouterAddressRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your NeoRouter address.'**
  String get aiNeoRouterAddressRequired;

  /// No description provided for @aiNeoRouterKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a NeoRouter API key.'**
  String get aiNeoRouterKeyRequired;

  /// No description provided for @aiNeoRouterSaveConnection.
  ///
  /// In en, this message translates to:
  /// **'Save connection'**
  String get aiNeoRouterSaveConnection;

  /// No description provided for @aiNeoRouterContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get aiNeoRouterContinue;

  /// No description provided for @assistTitle.
  ///
  /// In en, this message translates to:
  /// **'NeoAccess Assistant'**
  String get assistTitle;

  /// No description provided for @assistMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning.'**
  String get assistMorning;

  /// No description provided for @assistAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon.'**
  String get assistAfternoon;

  /// No description provided for @assistEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening.'**
  String get assistEvening;

  /// No description provided for @assistIntro.
  ///
  /// In en, this message translates to:
  /// **'I can inspect and manage your servers, create snippets, and run SSH commands (always asking your approval before changing anything or running commands).'**
  String get assistIntro;

  /// No description provided for @assistPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Ask to inspect servers, run SSH commands, create snippets…'**
  String get assistPlaceholder;

  /// No description provided for @assistStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected via NeoRouter · {model}'**
  String assistStatusConnected(String model);

  /// No description provided for @assistStatusDisconnected.
  ///
  /// In en, this message translates to:
  /// **'NeoRouter not connected yet'**
  String get assistStatusDisconnected;

  /// No description provided for @assistSendHint.
  ///
  /// In en, this message translates to:
  /// **'Enter to send'**
  String get assistSendHint;

  /// No description provided for @assistOpen.
  ///
  /// In en, this message translates to:
  /// **'NeoAccess AI Assistant'**
  String get assistOpen;

  /// No description provided for @assistNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get assistNewChat;

  /// No description provided for @assistThinking.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get assistThinking;

  /// No description provided for @assistSteps.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 step} other{{count} steps}}'**
  String assistSteps(int count);

  /// No description provided for @assistWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your approval'**
  String get assistWaiting;

  /// No description provided for @assistAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow once'**
  String get assistAllow;

  /// No description provided for @assistNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get assistNotNow;

  /// No description provided for @assistFailed.
  ///
  /// In en, this message translates to:
  /// **'Request failed'**
  String get assistFailed;

  /// No description provided for @assistMessage.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get assistMessage;

  /// No description provided for @assistSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get assistSend;

  /// No description provided for @assistStartStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Check server status'**
  String get assistStartStatusTitle;

  /// No description provided for @assistStartStatusCaption.
  ///
  /// In en, this message translates to:
  /// **'List my servers and test connectivity'**
  String get assistStartStatusCaption;

  /// No description provided for @assistStartStatusPrompt.
  ///
  /// In en, this message translates to:
  /// **'List my servers and test if they are reachable.'**
  String get assistStartStatusPrompt;

  /// No description provided for @assistStartSshTitle.
  ///
  /// In en, this message translates to:
  /// **'Run an SSH command'**
  String get assistStartSshTitle;

  /// No description provided for @assistStartSshCaption.
  ///
  /// In en, this message translates to:
  /// **'Inspect uptime, disk usage, or logs over SSH'**
  String get assistStartSshCaption;

  /// No description provided for @assistStartSshPrompt.
  ///
  /// In en, this message translates to:
  /// **'List my SSH servers so I can run a quick health check command.'**
  String get assistStartSshPrompt;

  /// No description provided for @assistStartAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a new server'**
  String get assistStartAddTitle;

  /// No description provided for @assistStartAddCaption.
  ///
  /// In en, this message translates to:
  /// **'Create an SSH, SFTP, Docker, VNC, or Proxmox host'**
  String get assistStartAddCaption;

  /// No description provided for @assistStartAddPrompt.
  ///
  /// In en, this message translates to:
  /// **'Help me add a new server to NeoAccess.'**
  String get assistStartAddPrompt;

  /// No description provided for @assistStartSnippetTitle.
  ///
  /// In en, this message translates to:
  /// **'Create a snippet'**
  String get assistStartSnippetTitle;

  /// No description provided for @assistStartSnippetCaption.
  ///
  /// In en, this message translates to:
  /// **'Save a reusable shell command for quick execution'**
  String get assistStartSnippetCaption;

  /// No description provided for @assistStartSnippetPrompt.
  ///
  /// In en, this message translates to:
  /// **'Create a useful system diagnostics snippet for Linux servers.'**
  String get assistStartSnippetPrompt;
}

class _AppL10nDelegate extends LocalizationsDelegate<AppL10n> {
  const _AppL10nDelegate();

  @override
  Future<AppL10n> load(Locale locale) {
    return SynchronousFuture<AppL10n>(lookupAppL10n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppL10nDelegate old) => false;
}

AppL10n lookupAppL10n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppL10nDe();
    case 'en':
      return AppL10nEn();
  }

  throw FlutterError(
    'AppL10n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
