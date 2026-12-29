import 'package:web/web.dart' as web;

void navigateSameTab(String url) {
  web.window.location.assign(url);
}

void clearConnectQueryFromUrl() {
  final current = Uri.base;
  if (!current.queryParameters.containsKey('connect') &&
      !current.queryParameters.containsKey('connect_error')) {
    return;
  }
  final remaining = Map<String, String>.from(current.queryParameters)
    ..remove('connect')
    ..remove('connect_error');
  final clean = current.replace(
    queryParameters: remaining.isEmpty ? null : remaining,
  );
  web.window.history.replaceState(null, '', clean.toString());
}
