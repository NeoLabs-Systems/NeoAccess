import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the session cookie of native apps in the platform's credential store
/// (Android Keystore, macOS Keychain, Windows DPAPI). It is stored together
/// with its server, so it is never offered to a different one.
class SessionStore {
  const SessionStore();

  static const String _key = 'auth.session';
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    // The data-protection keychain needs a team-signed app; releases are not.
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  Future<String?> read(String server) async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final saved = jsonDecode(raw);
      if (saved is! Map || saved['server'] != server) return null;
      return saved['cookie'] as String?;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Without a working credential store the user just signs in again next time;
  /// the cookie is never written anywhere unprotected instead.
  Future<void> write(String server, String cookie) async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode(<String, String>{'server': server, 'cookie': cookie}),
      );
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }
}
