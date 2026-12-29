import 'package:neolabs_flutter/neolabs_flutter.dart';

import 'account_export_stub.dart'
    if (dart.library.js_interop) 'account_export_web.dart'
    as exporter;

/// Saves a downloaded account export file (browser download on web).
Future<void> saveAccountExport(NeoDownload file) => exporter.saveDownload(file);
