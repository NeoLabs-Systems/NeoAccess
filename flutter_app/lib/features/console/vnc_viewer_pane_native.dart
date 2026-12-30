import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/api_client.dart';
import '../../l10n/gen/app_localizations.dart';
import 'console_status_bar.dart';
import 'native_socket.dart';
import 'vnc_input.dart';

Widget buildPlatformVncViewer({
  required NeoAccessApi api,
  required String hostId,
}) => _NativeVncViewer(api: api, hostId: hostId);

/// Mouse: used directly. Touch: tap clicks, long press right-clicks, one finger
/// drags, two fingers zoom and move the view.
class _NativeVncViewer extends StatefulWidget {
  const _NativeVncViewer({required this.api, required this.hostId});

  final NeoAccessApi api;
  final String hostId;

  @override
  State<_NativeVncViewer> createState() => _NativeVncViewerState();
}

class _NativeVncViewerState extends State<_NativeVncViewer> {
  static const int _tileHeader = 10;
  static const Duration _moveInterval = Duration(milliseconds: 35);

  /// Text the hidden field always holds, so a deletion can be noticed.
  static const String _imeAnchor = '\u200b\u200b';

  final FocusNode _focus = FocusNode();
  final FocusNode _imeFocus = FocusNode();
  final TextEditingController _ime = TextEditingController(text: _imeAnchor);
  final Map<PhysicalKeyboardKey, int> _heldKeys = <PhysicalKeyboardKey, int>{};

  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _messages;
  Timer? _pingTimer;
  Timer? _retryTimer;
  Timer? _moveTimer;
  int _retries = 0;
  int _connection = 0;

  ConsoleLink _link = ConsoleLink.connecting;
  String? _detail;
  String _quality = 'auto';
  int? _rttMs;

  ui.Image? _screen;
  Size _remote = Size.zero;
  Future<void> _painting = Future<void>.value();

  Size _view = Size.zero;
  double _zoom = 1;
  Offset _pan = Offset.zero;
  double _zoomAtStart = 1;
  Offset _contentAtFocal = Offset.zero;
  bool _dragging = false;
  Offset _touchDown = Offset.zero;
  Offset _lastPoint = Offset.zero;
  (Offset, int)? _pendingMove;

  @override
  void initState() {
    super.initState();
    unawaited(_connect());
  }

  @override
  void dispose() {
    _closeSocket();
    _moveTimer?.cancel();
    _screen?.dispose();
    _focus.dispose();
    _imeFocus.dispose();
    _ime.dispose();
    super.dispose();
  }

  void _closeSocket() {
    _connection++;
    _pingTimer?.cancel();
    _retryTimer?.cancel();
    unawaited(_messages?.cancel());
    _messages = null;
    // The close handshake may fail on a dead connection; nothing to do then.
    unawaited(_socket?.sink.close().catchError((Object _) {}));
    _socket = null;
  }

  void _setLink(ConsoleLink link, [String? detail]) {
    if (!mounted) return;
    setState(() {
      _link = link;
      _detail = detail;
    });
  }

  void _sendJson(Map<String, Object> message) =>
      _socket?.sink.add(jsonEncode(message));

  Future<void> _connect() async {
    _closeSocket();
    _heldKeys.clear();
    final connection = _connection;
    _setLink(ConsoleLink.connecting);
    final socket = openNativeSocket(widget.api, '/ws/vnc/${widget.hostId}');
    _socket = socket;
    _messages = socket.stream.listen(
      (message) {
        if (message is String) {
          _onControl(message);
        } else {
          final tile = message is Uint8List
              ? message
              : Uint8List.fromList(message as List<int>);
          _painting = _painting.then((_) => _onTile(tile, connection));
        }
      },
      onError: (Object _) {},
      onDone: () => _onClosed(connection),
    );
    try {
      await socket.ready;
      if (connection != _connection) return;
      _sendJson({'type': 'quality', 'mode': _quality});
      _pingTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _sendJson({
          'type': 'ping',
          'ts': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {
      // The stream reports the end of the connection too; see _onClosed.
    }
  }

  void _onClosed(int connection) {
    if (!mounted || connection != _connection) return;
    _pingTimer?.cancel();
    // The server said why (bad password, host down): retrying on its own would
    // only repeat it and could lock the account.
    if (_link == ConsoleLink.failed) return;
    _setLink(ConsoleLink.connecting, AppL10n.of(context).consoleConnectFailed);
    final seconds = math.min(1 << math.min(_retries++, 4), 15);
    _retryTimer = Timer(Duration(seconds: seconds), () => unawaited(_connect()));
  }

  void _onControl(String raw) {
    final Object? message;
    try {
      message = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (message is! Map) return;
    switch (message['type']) {
      case 'init':
        _retries = 0;
        _setRemoteSize(message);
        final name = '${message['name'] ?? ''}';
        _setLink(ConsoleLink.connected, name.isEmpty ? null : name);
      case 'resize':
        _setRemoteSize(message);
      case 'pong':
        final sent = message['ts'];
        if (sent is int && mounted) {
          setState(
            () => _rttMs = math.max(
              1,
              DateTime.now().millisecondsSinceEpoch - sent,
            ),
          );
        }
      case 'status':
        _setLink(ConsoleLink.connecting, message['detail'] as String?);
      case 'error':
        _setLink(ConsoleLink.failed, '${message['message'] ?? ''}');
    }
  }

  void _setRemoteSize(Map<dynamic, dynamic> message) {
    if (!mounted) return;
    final size = Size(
      (message['width'] as num).toDouble(),
      (message['height'] as num).toDouble(),
    );
    setState(() {
      if (size != _remote) {
        _screen?.dispose();
        _screen = null;
      }
      _remote = size;
    });
  }

  /// Draws one JPEG tile onto the screen image, then lets the server send the
  /// next one. The ack is sent even for a broken tile, or the stream stalls.
  Future<void> _onTile(Uint8List data, int connection) async {
    final clock = Stopwatch()..start();
    try {
      if (connection != _connection ||
          data.length <= _tileHeader ||
          data[0] != 1 ||
          _remote.isEmpty) {
        return;
      }
      final header = ByteData.sublistView(data, 0, _tileHeader);
      final target = Rect.fromLTWH(
        header.getUint16(2).toDouble(),
        header.getUint16(4).toDouble(),
        header.getUint16(6).toDouble(),
        header.getUint16(8).toDouble(),
      );
      final size = _remote;
      final codec = await ui.instantiateImageCodec(
        Uint8List.sublistView(data, _tileHeader),
      );
      final tile = (await codec.getNextFrame()).image;
      codec.dispose();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final previous = _screen;
      if (previous != null) canvas.drawImage(previous, Offset.zero, Paint());
      canvas.drawImageRect(
        tile,
        Offset.zero & Size(tile.width.toDouble(), tile.height.toDouble()),
        target,
        Paint(),
      );
      final picture = recorder.endRecording();
      final next = await picture.toImage(
        size.width.toInt(),
        size.height.toInt(),
      );
      picture.dispose();
      tile.dispose();
      if (!mounted || connection != _connection || size != _remote) {
        next.dispose();
        return;
      }
      final old = _screen;
      setState(() => _screen = next);
      old?.dispose();
    } catch (_) {
      // An undecodable tile is skipped; the next update repaints the area.
    } finally {
      if (connection == _connection) {
        _sendJson({'type': 'ack', 'rttMs': clock.elapsedMilliseconds});
      }
    }
  }

  // View geometry

  double get _scale => _remote.isEmpty || _view.isEmpty
      ? 1
      : math.min(_view.width / _remote.width, _view.height / _remote.height) *
            _zoom;

  Offset get _origin =>
      Offset(
        (_view.width - _remote.width * _scale) / 2,
        (_view.height - _remote.height * _scale) / 2,
      ) +
      _pan;

  Offset _toRemote(Offset local) {
    final point = (local - _origin) / _scale;
    return Offset(
      point.dx.clamp(0, math.max(0, _remote.width - 1)).roundToDouble(),
      point.dy.clamp(0, math.max(0, _remote.height - 1)).roundToDouble(),
    );
  }

  Offset _clampPan(Offset pan) {
    final x = math.max(0.0, (_remote.width * _scale - _view.width) / 2);
    final y = math.max(0.0, (_remote.height * _scale - _view.height) / 2);
    return Offset(pan.dx.clamp(-x, x), pan.dy.clamp(-y, y));
  }

  // Input

  void _pointer(Offset local, int mask) {
    if (_link != ConsoleLink.connected) return;
    _moveTimer?.cancel();
    _moveTimer = null;
    _pendingMove = null;
    _lastPoint = _toRemote(local);
    _sendPointer(_lastPoint, mask);
  }

  void _sendPointer(Offset remote, int mask) => _sendJson({
    'type': 'pointer',
    'x': remote.dx.toInt(),
    'y': remote.dy.toInt(),
    'mask': mask,
  });

  /// Moves are sent at most every 35 ms so slow links are not flooded.
  void _pointerMove(Offset local, int mask) {
    if (_link != ConsoleLink.connected) return;
    _lastPoint = _toRemote(local);
    if (_moveTimer != null) {
      _pendingMove = (_lastPoint, mask);
      return;
    }
    _sendPointer(_lastPoint, mask);
    _moveTimer = Timer(_moveInterval, () {
      _moveTimer = null;
      final pending = _pendingMove;
      _pendingMove = null;
      if (pending != null && mounted) _sendPointer(pending.$1, pending.$2);
    });
  }

  void _click(Offset local, int mask) {
    _pointer(local, 0);
    _pointer(local, mask);
    _pointer(local, 0);
  }

  void _wheel(bool up) {
    if (_link != ConsoleLink.connected) return;
    _sendPointer(_lastPoint, up ? 8 : 16);
    _sendPointer(_lastPoint, 0);
  }

  void _key(int keysym, bool down) {
    if (_link != ConsoleLink.connected) return;
    _sendJson({'type': 'key', 'keysym': keysym, 'down': down});
  }

  void _typeKey(int keysym) {
    _key(keysym, true);
    _key(keysym, false);
  }

  void _releaseKeys() {
    for (final keysym in _heldKeys.values) {
      _key(keysym, false);
    }
    _heldKeys.clear();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      final keysym = _heldKeys.remove(event.physicalKey);
      if (keysym == null) return KeyEventResult.ignored;
      _key(keysym, false);
      return KeyEventResult.handled;
    }
    final keysym = keysymForKey(event.logicalKey, event.character);
    if (keysym == null) return KeyEventResult.ignored;
    _heldKeys[event.physicalKey] = keysym;
    _key(keysym, true);
    return KeyEventResult.handled;
  }

  void _onImeChanged(String text) {
    if (text == _imeAnchor) return;
    if (text.length < _imeAnchor.length) {
      _typeKey(keysymBackspace);
    } else {
      for (final rune in text.replaceAll('\u200b', '').runes) {
        _typeKey(rune == 0x0a ? keysymEnter : keysymForRune(rune));
      }
    }
    _ime.value = const TextEditingValue(
      text: _imeAnchor,
      selection: TextSelection.collapsed(offset: _imeAnchor.length),
    );
  }

  void _toggleKeyboard() {
    if (_imeFocus.hasFocus) {
      _focus.requestFocus();
    } else {
      _imeFocus.requestFocus();
    }
  }

  void _ctrlAltDelete() {
    const keys = <int>[keysymControl, keysymAlt, keysymDelete];
    for (final keysym in keys) {
      _key(keysym, true);
    }
    for (final keysym in keys.reversed) {
      _key(keysym, false);
    }
  }

  void _setQuality(String mode) {
    setState(() => _quality = mode);
    _sendJson({'type': 'quality', 'mode': mode});
    _sendJson({'type': 'refresh'});
  }

  void _onScaleStart(ScaleStartDetails details) {
    if (details.pointerCount == 1) {
      _dragging = true;
      // Press where the finger landed, not where the drag was recognized.
      _pointer(_touchDown, 1);
      _pointerMove(details.localFocalPoint, 1);
    } else {
      _zoomAtStart = _zoom;
      _contentAtFocal = (details.localFocalPoint - _origin) / _scale;
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_dragging) {
      _pointerMove(details.localFocalPoint, 1);
      return;
    }
    if (details.pointerCount < 2) return;
    setState(() {
      _zoom = (_zoomAtStart * details.scale).clamp(1.0, 8.0);
      // Keep the point under the fingers where it is.
      final centered = Offset(
        (_view.width - _remote.width * _scale) / 2,
        (_view.height - _remote.height * _scale) / 2,
      );
      _pan = _clampPan(
        details.localFocalPoint - _contentAtFocal * _scale - centered,
      );
    });
  }

  void _onScaleEnd(ScaleEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    _moveTimer?.cancel();
    _moveTimer = null;
    _pendingMove = null;
    _sendPointer(_lastPoint, 0);
  }

  Widget _screenView() {
    return LayoutBuilder(
      builder: (context, constraints) {
        _view = constraints.biggest;
        _pan = _clampPan(_pan);
        return Listener(
          onPointerDown: (e) {
            if (!_imeFocus.hasFocus) _focus.requestFocus();
            if (e.kind == PointerDeviceKind.mouse) {
              _pointer(e.localPosition, rfbButtonMask(e.buttons));
            } else {
              _touchDown = e.localPosition;
            }
          },
          onPointerMove: (e) {
            if (e.kind == PointerDeviceKind.mouse) {
              _pointerMove(e.localPosition, rfbButtonMask(e.buttons));
            }
          },
          onPointerUp: (e) {
            if (e.kind == PointerDeviceKind.mouse) {
              _pointer(e.localPosition, rfbButtonMask(e.buttons));
            }
          },
          onPointerHover: (e) => _pointerMove(e.localPosition, 0),
          onPointerSignal: (e) {
            if (e is PointerScrollEvent && e.scrollDelta.dy != 0) {
              _wheel(e.scrollDelta.dy < 0);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            supportedDevices: const <PointerDeviceKind>{
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
            },
            onTapUp: (d) => _click(d.localPosition, 1),
            onLongPressStart: (d) => _click(d.localPosition, 4),
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            child: ClipRect(
              child: CustomPaint(
                size: Size.infinite,
                painter: _ScreenPainter(_screen, _origin, _scale),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppL10n.of(context);
    Widget action(String tooltip, IconData icon, VoidCallback onPressed) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon, size: 18),
        );
    final status =
        _detail ??
        switch (_link) {
          ConsoleLink.connecting => t.consoleConnecting,
          ConsoleLink.connected => t.consoleConnected,
          ConsoleLink.failed => t.consoleDisconnected,
        };
    return Column(
      children: <Widget>[
        ConsoleStatusBar(
          link: _link,
          text: _rttMs == null || _link != ConsoleLink.connected
              ? status
              : '$status · $_rttMs ms',
          onReconnect: () {
            _retries = 0;
            unawaited(_connect());
          },
          actions: <Widget>[
            action(
              t.consoleKeyboard,
              Icons.keyboard_alt_outlined,
              _toggleKeyboard,
            ),
            action(
              t.consoleScrollUp,
              Icons.keyboard_arrow_up_rounded,
              () => _wheel(true),
            ),
            action(
              t.consoleScrollDown,
              Icons.keyboard_arrow_down_rounded,
              () => _wheel(false),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: '',
              icon: const Icon(Icons.more_vert_rounded, size: 18),
              onSelected: (run) => run(),
              itemBuilder: (_) => <PopupMenuEntry<VoidCallback>>[
                PopupMenuItem<VoidCallback>(
                  value: _ctrlAltDelete,
                  child: const Text('Ctrl+Alt+Del'),
                ),
                PopupMenuItem<VoidCallback>(
                  value: () => _typeKey(keysymEscape),
                  child: const Text('Esc'),
                ),
                PopupMenuItem<VoidCallback>(
                  value: () => _typeKey(keysymTab),
                  child: const Text('Tab'),
                ),
                const PopupMenuDivider(),
                PopupMenuItem<VoidCallback>(
                  enabled: false,
                  child: Text(t.consoleQuality),
                ),
                for (final (mode, label) in <(String, String)>[
                  ('auto', t.consoleQualityAuto),
                  ('high', t.consoleQualityHigh),
                  ('medium', t.consoleQualityMedium),
                  ('low', t.consoleQualityLow),
                ])
                  CheckedPopupMenuItem<VoidCallback>(
                    checked: mode == _quality,
                    value: () => _setQuality(mode),
                    child: Text(label),
                  ),
              ],
            ),
          ],
        ),
        Expanded(
          child: ColoredBox(
            color: const Color(0xFF0A0F0C),
            child: Focus(
              focusNode: _focus,
              autofocus: true,
              onKeyEvent: _onKey,
              onFocusChange: (focused) {
                if (!focused) _releaseKeys();
              },
              child: Stack(
                children: <Widget>[
                  // Off-screen target for the on-screen keyboard.
                  Positioned(
                    left: 0,
                    bottom: 0,
                    width: 1,
                    height: 1,
                    child: Opacity(
                      opacity: 0,
                      child: TextField(
                        controller: _ime,
                        focusNode: _imeFocus,
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.visiblePassword,
                        textInputAction: TextInputAction.none,
                        onChanged: _onImeChanged,
                        onEditingComplete: () => _typeKey(keysymEnter),
                      ),
                    ),
                  ),
                  Positioned.fill(child: _screenView()),
                  if (_link != ConsoleLink.connected)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: const Color(0xDB0A0F0C),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                status,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFFAEB7A6),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ScreenPainter extends CustomPainter {
  const _ScreenPainter(this.screen, this.origin, this.scale);

  final ui.Image? screen;
  final Offset origin;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final image = screen;
    if (image == null) return;
    final source = Size(image.width.toDouble(), image.height.toDouble());
    canvas.drawImageRect(
      image,
      Offset.zero & source,
      origin & (source * scale),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_ScreenPainter old) =>
      old.screen != screen || old.origin != origin || old.scale != scale;
}
