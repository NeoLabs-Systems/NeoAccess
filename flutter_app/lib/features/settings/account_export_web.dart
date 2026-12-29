import 'dart:js_interop';

import 'package:neolabs_flutter/neolabs_flutter.dart';
import 'package:web/web.dart' as web;

Future<void> saveDownload(NeoDownload file) async {
  final blob = web.Blob(
    <JSAny>[file.bytes.toJS].toJS,
    web.BlobPropertyBag(type: file.mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = file.filename
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
