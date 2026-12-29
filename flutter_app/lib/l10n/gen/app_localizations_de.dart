// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppL10nDe extends AppL10n {
  AppL10nDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'NeoAccess';

  @override
  String get appSubtitle =>
      'Self-Hosted-Workspace für SSH, VNC/ARD, Proxmox und IP-KVM.';

  @override
  String get navServers => 'Server';

  @override
  String get navConsole => 'Konsole';

  @override
  String get navSnippets => 'Snippets';

  @override
  String get navAdmin => 'Admin';

  @override
  String get navSettings => 'Einstellungen';

  @override
  String get navQuickSearch => 'Suchen';

  @override
  String get commonCancel => 'Abbrechen';

  @override
  String get commonSave => 'Speichern';

  @override
  String get commonCreate => 'Erstellen';

  @override
  String get commonDelete => 'Löschen';

  @override
  String get commonEdit => 'Bearbeiten';

  @override
  String get commonClose => 'Schließen';

  @override
  String get commonRefresh => 'Aktualisieren';

  @override
  String get commonConnect => 'Verbinden';

  @override
  String get commonDisconnect => 'Trennen';

  @override
  String get commonTest => 'Testen';

  @override
  String get commonCopy => 'Kopieren';

  @override
  String get commonCopied => 'Kopiert';

  @override
  String get commonAdd => 'Hinzufügen';

  @override
  String get commonSearch => 'Suchen';

  @override
  String get commonAll => 'Alle';

  @override
  String get commonYes => 'Ja';

  @override
  String get commonNo => 'Nein';

  @override
  String get commonActive => 'Aktiv';

  @override
  String get commonDisabled => 'Deaktiviert';

  @override
  String get commonEnabled => 'Aktiviert';

  @override
  String get commonUnknown => 'Unbekannt';

  @override
  String get commonLoading => 'Wird geladen…';

  @override
  String get commonBack => 'Zurück';

  @override
  String get commonOr => 'oder';

  @override
  String get commonServerUnreachable => 'Server nicht erreichbar';

  @override
  String get authSignIn => 'Anmelden';

  @override
  String get authCreateAccount => 'Konto erstellen';

  @override
  String get authCreateAdminAccount => 'Admin-Konto erstellen';

  @override
  String get authSignInTitle => 'Bei NeoAccess anmelden';

  @override
  String get authSetupTitle => 'NeoAccess einrichten';

  @override
  String get authSetupSubtitle =>
      'Erstellen Sie das erste Administratorkonto für diese Instanz.';

  @override
  String get authUsername => 'Benutzername';

  @override
  String get authUsernameOrEmail => 'Benutzername oder E-Mail';

  @override
  String get authEmail => 'E-Mail';

  @override
  String get authEmailOptional => 'E-Mail (optional)';

  @override
  String get authPassword => 'Passwort';

  @override
  String get authTotpCode => 'Zwei-Faktor-Code';

  @override
  String get authTotpHint =>
      'Geben Sie den 6-stelligen Code aus Ihrer Authenticator-App ein.';

  @override
  String get authSubmitSignIn => 'Anmelden';

  @override
  String get authSubmitCreate => 'Konto erstellen';

  @override
  String get authSwitchToRegister => 'Neues Konto erstellen';

  @override
  String get authSwitchToSignIn => 'Bereits ein Konto? Anmelden';

  @override
  String get authSignOut => 'Abmelden';

  @override
  String get authUsernamePasswordRequired =>
      'Bitte Benutzername und Passwort eingeben.';

  @override
  String get authTotpRequired =>
      'Bitte den 6-stelligen Authenticator-Code eingeben.';

  @override
  String get qrSignIn => 'Mit QR-Code anmelden';

  @override
  String get qrSignInHint =>
      'Mit einem angemeldeten Gerät scannen, um diesen Browser zu bestätigen.';

  @override
  String qrRefreshesIn(String seconds) {
    return 'Erneuert sich in $seconds s';
  }

  @override
  String get qrWaitingForCode => 'Warte auf Code…';

  @override
  String get qrSignInNewCode => 'Neuer Code';

  @override
  String get qrShowCode => 'QR-Code anzeigen';

  @override
  String get qrSignInDeclined => 'QR-Anmeldung wurde abgelehnt.';

  @override
  String qrSignInScanned(String device) {
    return 'Warte auf Bestätigung auf $device…';
  }

  @override
  String get qrApproveTitle => 'QR-Anmeldung bestätigen';

  @override
  String get qrApproveDescription =>
      'Fügen Sie einen NeoAccess-QR-Anmeldelink eines anderen Bildschirms ein, um ihn mit Ihrem angemeldeten Konto zu bestätigen.';

  @override
  String get qrApproveFieldLabel => 'QR-Anmeldelink';

  @override
  String get qrApproveFieldHint =>
      'http://…/app/?qr_login=1&challenge=…&secret=…';

  @override
  String get qrApproveButton => 'Anmeldung bestätigen';

  @override
  String get qrApproveSuccess => 'Anmeldung bestätigt.';

  @override
  String get qrApproveInvalid => 'Ungültiger QR-Anmeldelink.';

  @override
  String get hostsTitle => 'Server';

  @override
  String get hostsSubtitle =>
      'SSH-, VNC/ARD-, Proxmox-VE- und IP-KVM-Ziele an einem Ort.';

  @override
  String get hostsAddServer => 'Server hinzufügen';

  @override
  String get hostsNewGroup => 'Neue Gruppe';

  @override
  String get hostsGroupName => 'Gruppenname';

  @override
  String get hostsFilterAll => 'Alle';

  @override
  String get hostsFilterRemote => 'Remote';

  @override
  String get hostsFilterPlatforms => 'Plattformen';

  @override
  String get hostsEmptyTitle => 'Noch keine Server';

  @override
  String get hostsEmptyDescription =>
      'Fügen Sie Ihren ersten SSH-Host, VNC-Desktop, Proxmox-Cluster oder IP-KVM hinzu.';

  @override
  String get hostsNoMatches => 'Keine Server entsprechen Ihrem Filter.';

  @override
  String get hostsDeleteConfirmTitle => 'Server löschen?';

  @override
  String hostsDeleteConfirmBody(String name) {
    return '„$name“ aus dem Inventar entfernen? Gespeicherte Zugangsdaten für diesen Host werden ebenfalls gelöscht.';
  }

  @override
  String hostsTestOk(int latency) {
    return 'Erreichbar ($latency ms)';
  }

  @override
  String get hostsTestFailed => 'Nicht erreichbar';

  @override
  String get hostsAuthSaved => 'Gespeichert';

  @override
  String get hostsAuthNone => 'Nachfragen';

  @override
  String get hostEditorAddTitle => 'Server hinzufügen';

  @override
  String get hostEditorEditTitle => 'Server bearbeiten';

  @override
  String get hostEditorSectionConnection => 'Verbindung';

  @override
  String get hostEditorSectionAuth => 'Zugang';

  @override
  String get hostEditorSectionAdvanced => 'Erweitert';

  @override
  String get hostEditorCategory => 'Kategorie';

  @override
  String get hostEditorCategoryRemote => 'Remote-Zugriff';

  @override
  String get hostEditorCategoryPlatform => 'Plattform / Hypervisor';

  @override
  String get hostEditorProtocol => 'Protokoll';

  @override
  String get hostEditorName => 'Anzeigename';

  @override
  String get hostEditorHostname => 'Hostname oder IP';

  @override
  String get hostEditorPort => 'Port';

  @override
  String get hostEditorGroup => 'Gruppe';

  @override
  String get hostEditorNoGroup => 'Keine Gruppe';

  @override
  String get hostEditorAuthMethod => 'Authentifizierung';

  @override
  String get hostEditorAuthPassword => 'Passwort';

  @override
  String get hostEditorAuthKey => 'SSH-Privatschlüssel';

  @override
  String get hostEditorAuthToken => 'API-Token';

  @override
  String get hostEditorAuthNone => 'Keine / Interaktiv';

  @override
  String get hostEditorUsername => 'Benutzername';

  @override
  String get hostEditorTokenId => 'Token-ID (z. B. root@pam!neoaccess)';

  @override
  String get hostEditorSecretPassword => 'Passwort';

  @override
  String get hostEditorSecretKey => 'Privatschlüssel (PEM / OpenSSH)';

  @override
  String get hostEditorSecretToken => 'API-Token-Secret';

  @override
  String get hostEditorSecretKeepHint =>
      'Leer lassen, um gespeichertes Secret beizubehalten';

  @override
  String get hostEditorPassphrase => 'Schlüssel-Passphrase (optional)';

  @override
  String get hostEditorTags => 'Tags (kommagetrennt)';

  @override
  String get hostEditorNotes => 'Notizen';

  @override
  String get hostEditorScheme => 'Schema';

  @override
  String get hostEditorTlsVerify => 'TLS-Zertifikat prüfen';

  @override
  String get hostEditorKeepalive => 'Keepalive-Intervall (Sekunden)';

  @override
  String get hostEditorTimeout => 'Verbindungs-Timeout (Sekunden)';

  @override
  String get hostEditorStartupCmd => 'Startbefehl (optional)';

  @override
  String get hostEditorTestConnection => 'Verbindung testen';

  @override
  String get hostEditorValidationRequired =>
      'Name und Hostname sind erforderlich.';

  @override
  String get consoleTitle => 'Konsole';

  @override
  String get consoleEmptyTitle => 'Keine aktiven Sitzungen';

  @override
  String get consoleEmptyDescription =>
      'Wählen Sie einen Server, um ein interaktives SSH-Terminal, einen VNC/ARD-Desktop oder Proxmox zu öffnen.';

  @override
  String get consoleFocusMode => 'Fokusmodus';

  @override
  String get consoleExitFocusMode => 'Fokus beenden';

  @override
  String get consoleQuickOpen => 'Server öffnen';

  @override
  String get consoleRunSnippet => 'Snippet ausführen';

  @override
  String get consoleProxmoxResources => 'Cluster-Ressourcen';

  @override
  String get consoleProxmoxLoading => 'Lade Proxmox-Ressourcen…';

  @override
  String get consoleProxmoxEmpty => 'Keine Nodes, VMs oder Container gefunden.';

  @override
  String get consoleProxmoxStart => 'Starten';

  @override
  String get consoleProxmoxShutdown => 'Herunterfahren';

  @override
  String get consoleProxmoxReboot => 'Neustarten';

  @override
  String get consoleProxmoxStop => 'Stoppen';

  @override
  String consoleProxmoxActionSent(String action, String target) {
    return 'Aktion „$action“ an $target gesendet.';
  }

  @override
  String get consoleJetKvmHint =>
      'Öffnen Sie die JetKVM-Weboberfläche in einem neuen Tab oder hinterlegen Sie eine externe URL.';

  @override
  String get consoleOpenExternal => 'Web-UI öffnen';

  @override
  String get snippetsTitle => 'Snippets';

  @override
  String get snippetsSubtitle =>
      'Wiederverwendbare Befehle zur sofortigen Ausführung auf jedem SSH-Host.';

  @override
  String get snippetsAdd => 'Neues Snippet';

  @override
  String get snippetsEdit => 'Snippet bearbeiten';

  @override
  String get snippetsEmptyTitle => 'Noch keine Snippets';

  @override
  String get snippetsEmptyDescription =>
      'Speichern Sie häufig genutzte Shell-Befehle, um sie mit einem Klick auszuführen.';

  @override
  String get snippetsRun => 'Ausführen';

  @override
  String get snippetsSendToConsole => 'An Konsole senden';

  @override
  String get snippetsSelectHost => 'Auf Server ausführen';

  @override
  String get snippetsNoSshHosts =>
      'Fügen Sie zuerst einen SSH-Server hinzu, um Snippets auszuführen.';

  @override
  String get snippetsName => 'Name';

  @override
  String get snippetsDescription => 'Beschreibung';

  @override
  String get snippetsCommand => 'Befehl';

  @override
  String get snippetsTags => 'Tags (kommagetrennt)';

  @override
  String get snippetsRunning => 'Wird ausgeführt…';

  @override
  String snippetsExitCode(int code) {
    return 'Exit $code';
  }

  @override
  String get snippetsNoOutput => '(keine Ausgabe)';

  @override
  String get adminTitle => 'Administration';

  @override
  String get adminSubtitle =>
      'Instanzübersicht, Benutzerkonten, Registrierung und Audit-Protokoll.';

  @override
  String get adminNavOverview => 'Übersicht';

  @override
  String get adminNavUsers => 'Benutzer';

  @override
  String get adminNavAudit => 'Audit-Protokoll';

  @override
  String get adminNavSettings => 'Instanz';

  @override
  String get adminMetricUsers => 'Benutzer';

  @override
  String get adminMetricServers => 'Server';

  @override
  String get adminMetricActiveSessions => 'Aktive Sitzungen';

  @override
  String get adminMetricVersion => 'Version';

  @override
  String get adminAddUser => 'Benutzer hinzufügen';

  @override
  String get adminRoleAdmin => 'Admin';

  @override
  String get adminRoleUser => 'Mitglied';

  @override
  String get adminToggleAdmin => 'Admin-Rechte';

  @override
  String get adminToggleDisable => 'Konto deaktivieren';

  @override
  String get adminToggleEnable => 'Konto aktivieren';

  @override
  String get adminDeleteUser => 'Benutzer löschen';

  @override
  String get adminAllowRegistration => 'Selbstregistrierung erlauben';

  @override
  String get adminAllowRegistrationDesc =>
      'Neuen Benutzern erlauben, auf der Anmeldeseite ein Konto zu erstellen.';

  @override
  String get adminAuditEmpty => 'Noch keine Audit-Einträge vorhanden.';

  @override
  String get adminMakeAdmin => 'Admin-Rechte erteilen';

  @override
  String get settingsScopeAccount => 'Konto';

  @override
  String get settingsScopeApp => 'App';

  @override
  String get settingsSearchHint => 'Alle Einstellungen durchsuchen';

  @override
  String get settingsPageProfile => 'Profil';

  @override
  String get settingsPageProfileDescription =>
      'Ihr Benutzername, Ihre E-Mail, Ihre Rolle und das Abmelden.';

  @override
  String get settingsPageSecurity => 'Anmeldung & Sicherheit';

  @override
  String get settingsPageSecurityDescription =>
      'Zwei-Faktor-Authentifizierung und QR-Anmeldebestätigung.';

  @override
  String get settingsPageGeneral => 'Allgemein';

  @override
  String get settingsPageGeneralDescription =>
      'Darstellung und Sprache für diesen Browser.';

  @override
  String get settingsPageSystem => 'System';

  @override
  String get settingsPageSystemDescription =>
      'Server-Version, aktive Workspace-Statistiken und Verbindungsdetails.';

  @override
  String get settingsProfileRole => 'Rolle';

  @override
  String get settingsProfileCreated => 'Mitglied seit';

  @override
  String get settingsProfileSignOutDesc =>
      'Beendet Ihre aktuelle Sitzung in diesem Browser.';

  @override
  String get settings2faTitle => 'Zwei-Faktor-Authentifizierung (TOTP)';

  @override
  String get settings2faEnabledDesc =>
      'Ihr Konto ist mit einer Authenticator-App geschützt.';

  @override
  String get settings2faDisabledDesc =>
      'Fügen Sie einen zweiten Schritt mit einer Authenticator-App wie 1Password, Authy oder Google Authenticator hinzu.';

  @override
  String get settings2faEnableButton => '2FA aktivieren';

  @override
  String get settings2faStartSetup => 'Einrichtung starten';

  @override
  String get settings2faDisableButton => '2FA deaktivieren';

  @override
  String get settings2faScanHint =>
      'Scannen Sie diesen QR-Code mit Ihrer Authenticator-App oder geben Sie den Schlüssel manuell ein:';

  @override
  String get settings2faCodeLabel => 'Authenticator-Code';

  @override
  String get settings2faConfirmEnable => '2FA aktivieren';

  @override
  String get settingsCurrentPassword => 'Aktuelles Passwort';

  @override
  String get settings2faDisablePasswordLabel => 'Aktuelles Passwort';

  @override
  String get settings2faEnabledSuccess =>
      'Zwei-Faktor-Authentifizierung aktiviert.';

  @override
  String get settings2faDisabledSuccess =>
      'Zwei-Faktor-Authentifizierung deaktiviert.';

  @override
  String get settingsAppearance => 'Darstellung';

  @override
  String get settingsAppearanceDesc =>
      'Legen Sie fest, wie NeoAccess auf diesem Gerät aussieht.';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Hell';

  @override
  String get settingsThemeDark => 'Dunkel';

  @override
  String get settingsLanguage => 'Sprache';

  @override
  String get settingsLanguageDesc =>
      'Wählen Sie die Anzeigesprache für NeoAccess.';

  @override
  String get settingsLanguageSystem => 'Systemstandard';

  @override
  String get settingsLanguageEnglish => 'English';

  @override
  String get settingsLanguageGerman => 'Deutsch';

  @override
  String get settingsSystemServer => 'Server';

  @override
  String get settingsSystemVersion => 'Version';

  @override
  String get settingsSystemServersCount => 'Gespeicherte Server';

  @override
  String get settingsSystemOpenSessions => 'Offene Sitzungen';

  @override
  String get settingsUsernameDesc =>
      'Wird für die Anmeldung auf diesem Server verwendet.';

  @override
  String get settingsThisDevice => 'Dieses Gerät';

  @override
  String get settingsFestiveTitle => 'Saisonale Themen';

  @override
  String get settingsFestiveDesc =>
      'Dezente saisonale Effekte wie Winterschnee anzeigen.';

  @override
  String get settingsQrTitle => 'QR-Anmeldung';

  @override
  String get settingsScanLoginQr => 'Anmelde-QR scannen';

  @override
  String get settingsScanLoginQrDesc =>
      'Scannen Sie QR-Anmeldeanfragen von abgemeldeten Geräten und bestätigen Sie sie über diese Sitzung.';

  @override
  String get settingsQrCameraTitle => 'QR-Code scannen';

  @override
  String get settingsQrCameraHint =>
      'Richten Sie die Kamera auf den QR-Code auf dem anderen Bildschirm.';

  @override
  String get settingsQrCameraUnavailable =>
      'Kamera-QR-Scanning wird in diesem Browser nicht unterstützt. Scannen Sie den Code mit Ihrer Smartphone-Kamera, während Sie angemeldet sind.';

  @override
  String get settingsQrApproveDeviceTitle => 'Anmeldung bestätigen?';

  @override
  String get settingsQrApproveDeviceDesc =>
      'Diesem Gerät erlauben, sich bei Ihrem Konto anzumelden?';

  @override
  String get settingsQrDecline => 'Ablehnen';

  @override
  String get hostEditorIgnoreTls =>
      'Selbstsigniertes TLS-Zertifikat ignorieren';

  @override
  String get hostEditorIgnoreTlsDesc =>
      'Empfohlen für Homelab-Proxmox-VE-Nodes mit selbstsignierten Zertifikaten.';

  @override
  String get hostEditorSshPort => 'SSH-Port';

  @override
  String get hostEditorSshUser => 'SSH-Benutzer (optional)';

  @override
  String get proxmoxIgnoreTlsRetry =>
      'TLS-Zertifikat ignorieren & erneut versuchen';

  @override
  String get proxmoxOpenSsh => 'SSH';

  @override
  String get hostsUngrouped => 'Ohne Ordner';

  @override
  String get hostsSortName => 'Name (A–Z)';

  @override
  String get hostsSortProtocol => 'Protokoll';

  @override
  String get hostsServerStats => 'Server-Status';

  @override
  String get statsLoading => 'Lade Live-Serverdaten…';

  @override
  String get statsCpu => 'CPU-Auslastung';

  @override
  String get statsMemory => 'Arbeitsspeicher';

  @override
  String get statsDisk => 'Speicherbelegung';

  @override
  String get statsUptime => 'Laufzeit';

  @override
  String get statsLoad => 'Load Average';

  @override
  String get statsGuests => 'VMs & LXC';

  @override
  String statsCores(int count) {
    return '$count Kerne';
  }

  @override
  String statsGuestsActive(int running, int total) {
    return '$running / $total aktiv';
  }

  @override
  String get statsTcpOnlyNote =>
      'Host ist erreichbar. Live-Werte für CPU, RAM und Speicher sind für SSH- und Proxmox-VE-Hosts verfügbar.';

  @override
  String get navExtensions => 'Extensions';

  @override
  String get extensionsTitle => 'Extensions';

  @override
  String get extensionsSubtitle =>
      'Modulare Plugins, die NeoAccess um Sitzungsaufzeichnung, Automatisierung und Integrationen erweitern.';

  @override
  String get extensionsFilterAll => 'Alle';

  @override
  String get extensionsFilterEnabled => 'Aktiviert';

  @override
  String get extensionsFilterAvailable => 'Verfügbar';

  @override
  String get extensionsConfigure => 'Konfigurieren';

  @override
  String get extensionsOpenRecordings => 'Aufnahmen';

  @override
  String get extensionsEmpty => 'Keine Extensions entsprechen dem Filter.';

  @override
  String get recordingsTitle => 'Sitzungsaufnahmen';

  @override
  String get recordingsEmpty =>
      'Noch keine Aufnahmen vorhanden. Aktiviere den Session Recorder und öffne eine SSH- oder VNC-Sitzung.';

  @override
  String get recordingsPlay => 'Abspielen';

  @override
  String get recordingsPause => 'Pause';

  @override
  String get recordingsRestart => 'Neu starten';

  @override
  String get hostsWakeButton => 'Aufwecken';

  @override
  String hostsWakeSent(String name) {
    return 'Wake-on-LAN-Paket an $name gesendet.';
  }

  @override
  String get paletteHint =>
      'Zu einem Server, Snippet oder einer Seite springen…';

  @override
  String get paletteEmpty => 'Keine passenden Ergebnisse.';

  @override
  String get updatesTitle => 'Server-Updates';

  @override
  String get updatesHint =>
      'Auf GitHub Releases nach neuen NeoAccess-Serverversionen suchen oder den Release-Kanal wechseln.';

  @override
  String get updateChannel => 'Release-Kanal';

  @override
  String get updateChannelHint =>
      'Stable folgt offiziellen Releases; Beta enthält Vorabversionen.';

  @override
  String get channelStable => 'Stable';

  @override
  String get channelBeta => 'Beta';

  @override
  String get updateCheckNow => 'Jetzt prüfen';

  @override
  String get updateNeverChecked => 'Noch nicht geprüft';

  @override
  String lastChecked(String ago) {
    return 'Zuletzt geprüft $ago';
  }

  @override
  String get updateUpToDate => 'Aktuell';

  @override
  String get updateCheckFailed =>
      'GitHub Releases konnte nicht erreicht werden. Später erneut versuchen.';

  @override
  String get updateDetails => 'Details';

  @override
  String get updateContainerTitle => 'Über Container-Image verwaltet';

  @override
  String get updateContainerHint =>
      'Ziehe das neueste Image ghcr.io/neolabs-systems/neoaccess und erstelle den Container zum Aktualisieren neu.';

  @override
  String get updateNotGitTitle => 'Manuelles Update erforderlich';

  @override
  String get updateNotGitHint =>
      'Lade die neueste NeoAccess-Version im Download Centre oder über GitHub Releases herunter.';

  @override
  String get updateReadyTitle => 'Update verfügbar';

  @override
  String get updateReadySubtitle =>
      'Eine neuere NeoAccess-Version steht zur Installation bereit.';

  @override
  String get updateWhatsNew => 'Neuigkeiten';

  @override
  String get updateNow => 'Jetzt aktualisieren';

  @override
  String get updateConfirmTitle => 'NeoAccess jetzt aktualisieren?';

  @override
  String get updateConfirmMessage =>
      'Die Server-Datei wird ersetzt und NeoAccess startet kurz neu.';

  @override
  String get updatingTitle => 'NeoAccess wird aktualisiert…';

  @override
  String updatingToTitle(String version) {
    return 'Aktualisiere auf $version…';
  }

  @override
  String get updateReconnecting => 'Warte auf Neustart des Servers…';

  @override
  String get updateHandsOff =>
      'Du kannst diesen Tab offen lassen — die Verbindung wird automatisch wiederhergestellt.';

  @override
  String get updateDoneTitle => 'Update abgeschlossen';

  @override
  String get updateDoneReloading => 'NeoAccess wurde aktualisiert. Lade neu…';

  @override
  String get updateReload => 'Neu laden';

  @override
  String get updateFailedTitle => 'Update fehlgeschlagen';

  @override
  String get updateRetry => 'Erneut versuchen';

  @override
  String get timeJustNow => 'gerade eben';

  @override
  String timeMinutesAgo(int count) {
    return 'vor $count Min.';
  }

  @override
  String timeHoursAgo(int count) {
    return 'vor $count Std.';
  }

  @override
  String timeDaysAgo(int count) {
    return 'vor $count Tagen';
  }

  @override
  String get settingsDisplayName => 'Anzeigename';

  @override
  String get settingsDisplayNameDesc =>
      'Wird in der Seitenleiste angezeigt. Leer lassen, um deinen Benutzernamen zu verwenden.';

  @override
  String get settingsDisplayNameSaved => 'Anzeigename gespeichert.';

  @override
  String settingsEmailCurrent(String email) {
    return 'Aktuelle E-Mail: $email';
  }

  @override
  String get settingsEmailNotSet => 'Nicht festgelegt';

  @override
  String get settingsEmailPasswordHelp =>
      'Erforderlich, um deine Konto-E-Mail hinzuzufügen oder zu ändern.';

  @override
  String get settings2faOrRecoveryCode => '2FA- oder Wiederherstellungscode';

  @override
  String get settingsSaveEmail => 'E-Mail speichern';

  @override
  String get settingsEmailSaved => 'E-Mail-Adresse aktualisiert.';

  @override
  String get settingsYourData => 'Deine Daten';

  @override
  String get settingsExportMyData => 'Daten exportieren';

  @override
  String get settingsExportDesc =>
      'Lade eine JSON-Kopie deines Profils, deiner Server-Konfigurationen und Snippets herunter (ohne Zugangsdaten).';

  @override
  String get settingsExportButton => 'Exportieren';

  @override
  String get settingsExportedToast => 'Konto-Export heruntergeladen.';

  @override
  String get settingsDeleteAccount => 'Konto löschen';

  @override
  String get settingsDeleteAccountDesc =>
      'Löscht dein Konto, alle Server, Snippets und Aufnahmen unwiderruflich.';

  @override
  String get settingsDeleteAccountTitle => 'Konto dauerhaft löschen';

  @override
  String get settingsDeleteAccountMessage =>
      'Dadurch werden alle deine Daten unwiderruflich gelöscht. Gib zur Bestätigung deinen Benutzernamen ein.';

  @override
  String get settingsDeleteAdminBlocked =>
      'Administrator-Konten können nicht gelöscht werden, solange du der einzige Admin bist.';

  @override
  String settingsTypeToConfirm(String phrase) {
    return 'Gib „$phrase“ zur Bestätigung ein';
  }

  @override
  String get settingsPasswordSection => 'Passwort';

  @override
  String get settingsNewPassword => 'Neues Passwort';

  @override
  String get settingsConfirmNewPassword => 'Neues Passwort bestätigen';

  @override
  String get settingsChangePassword => 'Passwort ändern';

  @override
  String get settingsPasswordChanged =>
      'Passwort aktualisiert. Andere Sitzungen wurden abgemeldet.';

  @override
  String get settingsPasswordMismatch =>
      'Die neuen Passwörter stimmen nicht überein.';

  @override
  String get settingsPasswordTooShort => 'Verwende mindestens 8 Zeichen.';

  @override
  String get settingsActiveSessions => 'Aktive Sitzungen';

  @override
  String get settingsActiveSessionsDesc =>
      'Geräte, die aktuell in deinem NeoAccess-Konto angemeldet sind.';

  @override
  String get settingsSessionRevoke => 'Beenden';

  @override
  String get settingsSessionSignOutAll => 'Überall abmelden';

  @override
  String get settingsSessionEmpty => 'Keine aktiven Sitzungen gefunden.';

  @override
  String settingsSessionLastSeen(String ago) {
    return 'Zuletzt aktiv $ago';
  }
}
