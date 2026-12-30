/// Turns what a user types or pastes into the server field into the server's
/// base URL, or null when it is not a usable http(s) address.
///
/// People paste the address bar of the web client, so its own paths (`/app`,
/// `/login`), query, fragment and trailing slashes are dropped. A bare
/// `host[:port]` gets `http://` when the host can only be a private network
/// address and `https://` otherwise.
String? normalizeServerAddress(String rawValue) {
  final trimmed = rawValue.trim();
  if (trimmed.isEmpty) return null;
  final hasScheme = trimmed.contains('://');
  final uri = Uri.tryParse(hasScheme ? trimmed : 'http://$trimmed');
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  if (uri.host.contains(RegExp(r'[\s%]'))) return null;
  final scheme = hasScheme
      ? uri.scheme.toLowerCase()
      : (isPrivateNetworkHost(uri.host) ? 'http' : 'https');
  if (scheme != 'http' && scheme != 'https') return null;
  final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
  final port = uri.hasPort ? ':${uri.port}' : '';
  return '$scheme://${host.toLowerCase()}$port${_stripAppPath(uri.path)}';
}

String _stripAppPath(String path) {
  var result = path.replaceFirst(RegExp(r'/+$'), '');
  for (final suffix in const <String>['/login', '/app']) {
    if (result.toLowerCase().endsWith(suffix)) {
      result = result
          .substring(0, result.length - suffix.length)
          .replaceFirst(RegExp(r'/+$'), '');
    }
  }
  return result;
}

/// Loopback, RFC 1918, link-local, Tailscale CGNAT, `.local`, `.lan`, `.ts.net`.
bool isPrivateNetworkHost(String rawHost) {
  final host = rawHost.trim().toLowerCase();
  if (host == 'localhost' ||
      host == '::1' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local') ||
      host.endsWith('.lan') ||
      host.endsWith('.ts.net')) {
    return true;
  }
  final parts = host.split('.').map(int.tryParse).toList(growable: false);
  if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) {
    return false;
  }
  final first = parts[0]!;
  final second = parts[1]!;
  return first == 127 ||
      first == 10 ||
      (first == 192 && second == 168) ||
      (first == 172 && second >= 16 && second <= 31) ||
      (first == 169 && second == 254) ||
      (first == 100 && second >= 64 && second <= 127);
}
