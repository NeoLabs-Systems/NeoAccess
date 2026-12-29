import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';
import 'package:web/web.dart' as web;

import '../../l10n/gen/app_localizations.dart';

@JS('BarcodeDetector')
extension type _BarcodeDetector._(JSObject _) implements JSObject {
  external factory _BarcodeDetector(JSObject options);
  external JSPromise<JSArray<_DetectedBarcode>> detect(JSObject source);
}

@JS()
extension type _DetectedBarcode._(JSObject _) implements JSObject {
  external String get rawValue;
}

@JS('BarcodeDetector')
external JSAny? get _barcodeDetectorCtor;

int _scannerViewCounter = 0;

/// Opens a live camera QR scanner dialog in the browser using
/// `navigator.mediaDevices.getUserMedia` + `BarcodeDetector`.
Future<String?> openCameraQrScanner(BuildContext context) {
  return showDialog<String?>(
    context: context,
    builder: (_) => const _WebQrScannerDialog(),
  );
}

class _WebQrScannerDialog extends StatefulWidget {
  const _WebQrScannerDialog();

  @override
  State<_WebQrScannerDialog> createState() => _WebQrScannerDialogState();
}

class _WebQrScannerDialogState extends State<_WebQrScannerDialog> {
  late final String _viewType;
  web.HTMLVideoElement? _video;
  web.MediaStream? _stream;
  Timer? _pollTimer;
  String? _error;
  bool _starting = true;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _scannerViewCounter++;
    _viewType = 'neoaccess-qr-cam-$_scannerViewCounter';
    final video = web.HTMLVideoElement()
      ..autoplay = true
      ..muted = true
      ..setAttribute('playsinline', 'true');
    video.style
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'cover'
      ..borderRadius = '12px'
      ..backgroundColor = '#0E1511';
    _video = video;
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int _) => video,
    );
    unawaited(_startCamera());
  }

  Future<void> _startCamera() async {
    try {
      final constraints = <String, dynamic>{
        'video': <String, dynamic>{'facingMode': 'environment'},
        'audio': false,
      }.jsify()! as web.MediaStreamConstraints;
      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(constraints)
          .toDart;
      if (_closed || !mounted) {
        _stopStream(stream);
        return;
      }
      _stream = stream;
      _video?.srcObject = stream;
      await _video?.play().toDart;

      if (_barcodeDetectorCtor == null) {
        if (mounted) {
          setState(() {
            _starting = false;
            _error = AppL10n.of(context).settingsQrCameraUnavailable;
          });
        }
        return;
      }

      final detector = _BarcodeDetector(
        <String, dynamic>{'formats': <String>['qr_code']}.jsify()! as JSObject,
      );
      if (mounted) setState(() => _starting = false);

      _pollTimer = Timer.periodic(const Duration(milliseconds: 250), (_) async {
        final v = _video;
        if (_closed || !mounted || v == null || v.readyState < 2) return;
        try {
          final results = await detector.detect(v).toDart;
          for (final item in results.toDart) {
            final raw = item.rawValue.trim();
            if (raw.contains('qr_login=1') &&
                raw.contains('challenge=') &&
                raw.contains('secret=')) {
              _closed = true;
              _stopAll();
              if (mounted) Navigator.of(context).pop(raw);
              return;
            }
          }
        } catch (_) {}
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = AppL10n.of(context).settingsQrCameraUnavailable;
        });
      }
    }
  }

  void _stopStream(web.MediaStream? s) {
    if (s == null) return;
    final tracks = s.getTracks().toDart;
    for (final track in tracks) {
      track.stop();
    }
  }

  void _stopAll() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _stopStream(_stream);
    _stream = null;
  }

  @override
  void dispose() {
    _closed = true;
    _stopAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    return AlertDialog(
      title: Text(t.settingsQrCameraTitle),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              t.settingsQrCameraHint,
              style: TextStyle(fontSize: 13, color: p.textSecondary),
            ),
            const SizedBox(height: 14),
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.bgTertiary,
                  borderRadius: BorderRadius.circular(NeoRadius.control),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.videocam_off_outlined, color: p.textMuted, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(fontSize: 13, color: p.textSecondary, height: 1.4),
                      ),
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                height: 270,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(NeoRadius.card),
                      child: HtmlElementView(viewType: _viewType),
                    ),
                    if (_starting)
                      const CircularProgressIndicator(strokeWidth: 2),
                    IgnorePointer(
                      child: Container(
                        width: 180,
                        height: 180,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: p.accent.withValues(alpha: 0.85),
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(t.commonCancel),
        ),
      ],
    );
  }
}
