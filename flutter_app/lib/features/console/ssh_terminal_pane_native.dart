import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:xterm/xterm.dart';

import '../../core/api_client.dart';
import '../../l10n/gen/app_localizations.dart';
import 'console_status_bar.dart';
import 'native_socket.dart';

final Map<String, _NativeSshTerminalState> _openTerminals =
    <String, _NativeSshTerminalState>{};

Widget buildPlatformSshTerminal({
  required NeoAccessApi api,
  required String hostId,
  required String sessionKey,
  String? initialCommand,
}) => _NativeSshTerminal(
  api: api,
  hostId: hostId,
  sessionKey: sessionKey,
  initialCommand: initialCommand,
);

void sendTextToSshSession(String sessionKey, String text) =>
    _openTerminals[sessionKey]?._send(text);

/// Colors of the web viewer (internal/protocols/ssh/viewer.html).
const TerminalTheme _theme = TerminalTheme(
  cursor: Color(0xFFE1B052),
  selection: Color(0x47E1B052),
  foreground: Color(0xFFECEFE5),
  background: Color(0xFF0A0F0C),
  black: Color(0xFF1C261F),
  red: Color(0xFFDE8A78),
  green: Color(0xFF74C07C),
  yellow: Color(0xFFE1B052),
  blue: Color(0xFF6FB0A4),
  magenta: Color(0xFFC594C5),
  cyan: Color(0xFF6FB0A4),
  white: Color(0xFFECEFE5),
  brightBlack: Color(0xFF6B7567),
  brightRed: Color(0xFFE9A292),
  brightGreen: Color(0xFF84BA87),
  brightYellow: Color(0xFFEAC272),
  brightBlue: Color(0xFF89C7BC),
  brightMagenta: Color(0xFFD8A6D8),
  brightCyan: Color(0xFF89C7BC),
  brightWhite: Color(0xFFFFFFFF),
  searchHitBackground: Color(0xFFE1B052),
  searchHitBackgroundCurrent: Color(0xFF74C07C),
  searchHitForeground: Color(0xFF0A0F0C),
);

class _NativeSshTerminal extends StatefulWidget {
  const _NativeSshTerminal({
    required this.api,
    required this.hostId,
    required this.sessionKey,
    this.initialCommand,
  });

  final NeoAccessApi api;
  final String hostId;
  final String sessionKey;
  final String? initialCommand;

  @override
  State<_NativeSshTerminal> createState() => _NativeSshTerminalState();
}

class _NativeSshTerminalState extends State<_NativeSshTerminal> {
  late final Terminal _terminal = Terminal(
    maxLines: 10000,
    platform: switch (defaultTargetPlatform) {
      TargetPlatform.android => TerminalTargetPlatform.android,
      TargetPlatform.iOS => TerminalTargetPlatform.ios,
      TargetPlatform.macOS => TerminalTargetPlatform.macos,
      TargetPlatform.windows => TerminalTargetPlatform.windows,
      _ => TerminalTargetPlatform.linux,
    },
    onOutput: _onTerminalInput,
    onResize: (cols, rows, _, _) => _sendResize(cols, rows),
  );
  final TerminalController _selection = TerminalController();
  final FocusNode _focus = FocusNode();

  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _messages;
  ConsoleLink _link = ConsoleLink.connecting;
  String? _detail;
  bool _ctrl = false;

  bool get _touch =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _openTerminals[widget.sessionKey] = this;
    // The first layout tells the terminal its size, which the shell starts with.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_connect());
    });
  }

  @override
  void dispose() {
    if (_openTerminals[widget.sessionKey] == this) {
      _openTerminals.remove(widget.sessionKey);
    }
    _closeSocket();
    _selection.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _closeSocket() {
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

  Future<void> _connect() async {
    _closeSocket();
    _setLink(ConsoleLink.connecting);
    final command = widget.initialCommand?.trim() ?? '';
    final socket = openNativeSocket(widget.api, '/ws/ssh/${widget.hostId}', {
      'cols': '${_terminal.viewWidth}',
      'rows': '${_terminal.viewHeight}',
      if (command.isNotEmpty) 'cmd': command,
    });
    _socket = socket;
    // A character may be split across messages, so decoding keeps state.
    final output = const Utf8Decoder(
      allowMalformed: true,
    ).startChunkedConversion(_TerminalSink(_terminal));
    _messages = socket.stream.listen(
      (message) => message is String
          ? _onControl(message)
          : output.add(message as List<int>),
      onError: (Object _) {},
      onDone: () {
        if (_link != ConsoleLink.failed) _setLink(ConsoleLink.failed);
      },
    );
    try {
      await socket.ready;
    } catch (_) {
      if (_socket == socket && mounted) {
        _setLink(
          ConsoleLink.failed,
          AppL10n.of(context).consoleConnectFailed,
        );
      }
    }
  }

  void _onControl(String raw) {
    final Object? message;
    try {
      message = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (message is! Map) return;
    if (message['type'] == 'error') {
      final text = '${message['message'] ?? ''}';
      _setLink(ConsoleLink.failed, text);
      _terminal.write('\r\n\x1b[31m[NeoAccess] $text\x1b[0m\r\n');
      return;
    }
    if (message['type'] != 'status') return;
    switch (message['status']) {
      case 'connecting':
        _setLink(ConsoleLink.connecting, message['detail'] as String?);
      case 'connected':
        _setLink(ConsoleLink.connected);
        _sendResize(_terminal.viewWidth, _terminal.viewHeight);
      case 'disconnected':
        _setLink(ConsoleLink.failed);
    }
  }

  void _send(String text) {
    if (_link == ConsoleLink.connected) _socket?.sink.add(utf8.encode(text));
  }

  void _sendResize(int cols, int rows) {
    if (_link != ConsoleLink.connected) return;
    _socket?.sink.add(
      jsonEncode(<String, Object>{'type': 'resize', 'cols': cols, 'rows': rows}),
    );
  }

  void _onTerminalInput(String data) {
    if (_ctrl && data.length == 1) {
      final code = data.toUpperCase().codeUnitAt(0);
      setState(() => _ctrl = false);
      if (code >= 0x40 && code <= 0x5f) {
        _send(String.fromCharCode(code & 0x1f));
        return;
      }
    }
    _send(data);
  }

  Future<void> _copy() async {
    final range = _selection.selection;
    if (range == null) return;
    await Clipboard.setData(
      ClipboardData(text: _terminal.buffer.getText(range)),
    );
    _selection.clearSelection();
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text != null && mounted) _terminal.paste(text);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppL10n.of(context);
    final p = paletteOf(context);
    Widget key(String label, VoidCallback onTap, {bool active = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: OutlinedButton(
            onPressed: () {
              onTap();
              _focus.requestFocus();
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(42, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: active ? p.accentMuted : null,
            ),
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
        );
    return Column(
      children: <Widget>[
        ConsoleStatusBar(
          link: _link,
          text:
              _detail ??
              switch (_link) {
                ConsoleLink.connecting => t.consoleConnecting,
                ConsoleLink.connected => t.consoleConnected,
                ConsoleLink.failed => t.consoleDisconnected,
              },
          onReconnect: () => unawaited(_connect()),
          actions: <Widget>[
            IconButton(
              tooltip: t.consoleCopy,
              onPressed: _copy,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy_rounded, size: 17),
            ),
            IconButton(
              tooltip: t.consolePaste,
              onPressed: _paste,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.content_paste_rounded, size: 17),
            ),
          ],
        ),
        Expanded(
          child: TerminalView(
            _terminal,
            controller: _selection,
            focusNode: _focus,
            autofocus: true,
            deleteDetection: _touch,
            theme: _theme,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            textStyle: const TerminalStyle(
              fontSize: 13.5,
              fontFamily: 'packages/$kNeoFontPackage/$kNeoFontMono',
            ),
          ),
        ),
        Container(
          height: 44,
          color: p.bgSecondary,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            children: <Widget>[
              key('ESC', () => _terminal.keyInput(TerminalKey.escape)),
              key('TAB', () => _terminal.keyInput(TerminalKey.tab)),
              key('CTRL', () => setState(() => _ctrl = !_ctrl), active: _ctrl),
              key('CTRL+C', () => _send('\x03')),
              key('CTRL+D', () => _send('\x04')),
              key('CTRL+L', () => _send('\x0c')),
              key('↑', () => _terminal.keyInput(TerminalKey.arrowUp)),
              key('↓', () => _terminal.keyInput(TerminalKey.arrowDown)),
              key('←', () => _terminal.keyInput(TerminalKey.arrowLeft)),
              key('→', () => _terminal.keyInput(TerminalKey.arrowRight)),
            ],
          ),
        ),
      ],
    );
  }
}

class _TerminalSink implements Sink<String> {
  _TerminalSink(this._terminal);

  final Terminal _terminal;

  @override
  void add(String data) => _terminal.write(data);

  @override
  void close() {}
}
