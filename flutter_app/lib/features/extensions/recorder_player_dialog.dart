import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';

Future<void> showRecordingsWorkspaceDialog(
  BuildContext context, {
  required NeoAccessController controller,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _RecordingsListDialog(controller: controller),
  );
}

class _RecordingsListDialog extends StatefulWidget {
  const _RecordingsListDialog({required this.controller});

  final NeoAccessController controller;

  @override
  State<_RecordingsListDialog> createState() => _RecordingsListDialogState();
}

class _RecordingsListDialogState extends State<_RecordingsListDialog> {
  bool _loading = true;
  String? _error;
  List<SessionRecordingSummary> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.controller.api.listRecordings();
      if (mounted) setState(() => _items = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(SessionRecordingSummary rec) async {
    final t = AppL10n.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.commonDelete),
        content: Text(t.hostsDeleteConfirmBody('${rec.hostName} (${rec.startedAt})')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.commonDelete),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await widget.controller.api.deleteRecording(rec.id);
      await _load();
      if (mounted) showNeoToast(context, t.commonDelete);
    }
  }

  Future<void> _openPlayer(SessionRecordingSummary rec) async {
    try {
      final detail = await widget.controller.api.getRecording(rec.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _SessionReplayDialog(
          controller: widget.controller,
          detail: detail,
        ),
      );
    } catch (e) {
      if (mounted) showNeoToast(context, e.toString(), isError: true);
    }
  }

  String _formatDuration(int ms) {
    final sec = (ms / 1000).round();
    if (sec < 60) return '${sec}s';
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m}m ${s}s';
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 16, 14),
              child: Row(
                children: <Widget>[
                  Icon(Icons.videocam_outlined, size: 22, color: p.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.recordingsTitle,
                      style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                    ),
                  ),
                  IconButton(
                    tooltip: t.commonRefresh,
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.border),
            Flexible(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, style: TextStyle(color: p.danger)),
                    )
                  : _items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(28),
                      child: NeoAccessEmptyState(
                        icon: Icons.videocam_off_outlined,
                        title: t.recordingsTitle,
                        description: t.recordingsEmpty,
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, idx) {
                        final rec = _items[idx];
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: p.bgCard,
                            borderRadius: BorderRadius.circular(NeoRadius.card),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            children: <Widget>[
                              ProtocolBadge(
                                protocol: HostProtocol.fromValue(rec.protocol),
                                compact: true,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      rec.hostName,
                                      style: neoSectionTitleStyle(p),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${rec.startedAt.replaceFirst('T', ' ').replaceFirst('Z', ' UTC')} · ${_formatDuration(rec.durationMs)} · ${_formatSize(rec.sizeBytes)}',
                                      style: TextStyle(
                                        fontFamily: kNeoFontMono,
                                        package: kNeoFontPackage,
                                        fontSize: 11.5,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () => _openPlayer(rec),
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 16,
                                ),
                                label: Text(t.recordingsPlay),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: t.commonDelete,
                                onPressed: () => _delete(rec),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: p.danger,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionReplayDialog extends StatefulWidget {
  const _SessionReplayDialog({
    required this.controller,
    required this.detail,
  });

  final NeoAccessController controller;
  final SessionRecordingDetail detail;

  @override
  State<_SessionReplayDialog> createState() => _SessionReplayDialogState();
}

class _SessionReplayDialogState extends State<_SessionReplayDialog> {
  final ScrollController _scrollCtrl = ScrollController();
  Timer? _timer;
  bool _playing = true;
  double _speed = 1.0;
  int _positionMs = 0;

  int get _totalMs {
    final d = widget.detail.summary.durationMs;
    if (d > 0) return d;
    if (widget.detail.events.isNotEmpty) {
      return widget.detail.events.last.offsetMs.clamp(1000, 1 << 30);
    }
    return 1000;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.setFestiveSuppressed(true);
    });
    _startTicker();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollCtrl.dispose();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.setFestiveSuppressed(false);
    });
    super.dispose();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!_playing || !mounted) return;
      setState(() {
        _positionMs += (50 * _speed).round();
        if (_positionMs >= _totalMs) {
          _positionMs = _totalMs;
          _playing = false;
        }
      });
      if (_scrollCtrl.hasClients && _scrollCtrl.position.maxScrollExtent > 0) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  bool get _hasVisualFrames => widget.detail.events.any(
    (e) => e.stream == 'v' && e.data.startsWith('data:image/'),
  );

  Uint8List? _currentVisualFrameBytes() {
    String? latest;
    for (final ev in widget.detail.events) {
      if (ev.offsetMs <= _positionMs) {
        if (ev.stream == 'v' && ev.data.startsWith('data:image/')) {
          latest = ev.data;
        }
      } else {
        break;
      }
    }
    if (latest == null) return null;
    final comma = latest.indexOf(',');
    if (comma < 0) return null;
    try {
      return base64Decode(latest.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  String _renderedBuffer() {
    final term = _ReplayTerminalBuffer();
    for (final ev in widget.detail.events) {
      if (ev.offsetMs <= _positionMs) {
        if (ev.stream != 'v') {
          term.write(ev.data);
        }
      } else {
        break;
      }
    }
    return term.render();
  }

  String _fmtMs(int ms) {
    final totalSec = ms ~/ 1000;
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final summary = widget.detail.summary;
    final visualBytes = _hasVisualFrames ? _currentVisualFrameBytes() : null;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: <Widget>[
                  ProtocolBadge(
                    protocol: HostProtocol.fromValue(summary.protocol),
                    compact: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      summary.hostName,
                      style: neoSectionTitleStyle(p).copyWith(fontSize: 16),
                    ),
                  ),
                  SegmentedButton<double>(
                    showSelectedIcon: false,
                    segments: const <ButtonSegment<double>>[
                      ButtonSegment(value: 1.0, label: Text('1×')),
                      ButtonSegment(value: 2.0, label: Text('2×')),
                      ButtonSegment(value: 4.0, label: Text('4×')),
                    ],
                    selected: <double>{_speed},
                    onSelectionChanged: (s) => setState(() => _speed = s.first),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.border),
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: EdgeInsets.all(_hasVisualFrames ? 8 : 16),
                alignment: _hasVisualFrames
                    ? Alignment.center
                    : Alignment.topLeft,
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1310),
                  borderRadius: BorderRadius.circular(NeoRadius.card),
                  border: Border.all(color: p.border),
                ),
                child: _hasVisualFrames
                    ? (visualBytes != null
                          ? Image.memory(
                              visualBytes,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            )
                          : Text(
                              _renderedBuffer(),
                              style: const TextStyle(
                                fontFamily: kNeoFontMono,
                                package: kNeoFontPackage,
                                fontSize: 12.5,
                                color: Color(0xFFE6ECE8),
                              ),
                            ))
                    : SingleChildScrollView(
                        controller: _scrollCtrl,
                        child: SizedBox(
                          width: double.infinity,
                          child: SelectableText(
                            _renderedBuffer(),
                            style: const TextStyle(
                              fontFamily: kNeoFontMono,
                              package: kNeoFontPackage,
                              fontSize: 12.5,
                              height: 1.45,
                              color: Color(0xFFE6ECE8),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () {
                      setState(() {
                        if (_positionMs >= _totalMs) _positionMs = 0;
                        _playing = !_playing;
                      });
                    },
                    icon: Icon(
                      _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _playing ? t.recordingsPause : t.recordingsPlay,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: t.recordingsRestart,
                    onPressed: () => setState(() {
                      _positionMs = 0;
                      _playing = true;
                    }),
                    icon: const Icon(Icons.replay_rounded, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _fmtMs(_positionMs),
                    style: TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 12,
                      color: p.textSecondary,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: _positionMs.toDouble().clamp(0, _totalMs.toDouble()),
                      min: 0,
                      max: _totalMs.toDouble().clamp(1, double.infinity),
                      onChanged: (v) => setState(() => _positionMs = v.round()),
                    ),
                  ),
                  Text(
                    _fmtMs(_totalMs),
                    style: TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 12,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lightweight VT100/ANSI screen buffer for clean SSH/zsh replay without raw
/// control-character boxes (`□`), broken backspaces, or stray CR prompts.
class _ReplayTerminalBuffer {
  final List<List<String>> _lines = <List<String>>[<String>[]];
  int _row = 0;
  int _col = 0;

  void _ensureRow(int r) {
    while (_lines.length <= r) {
      _lines.add(<String>[]);
    }
  }

  void _putChar(String ch) {
    _ensureRow(_row);
    final line = _lines[_row];
    while (line.length < _col) {
      line.add(' ');
    }
    if (_col < line.length) {
      line[_col] = ch;
    } else {
      line.add(ch);
    }
    _col++;
  }

  void write(String input) {
    final codes = input.runes.toList();
    var i = 0;
    while (i < codes.length) {
      final c = codes[i];
      if (c == 0x1B) {
        // ESC sequence
        if (i + 1 >= codes.length) break;
        final next = codes[i + 1];
        if (next == 0x5B) {
          // CSI: ESC [ params finalByte
          i += 2;
          final paramBuf = StringBuffer();
          while (i < codes.length && codes[i] >= 0x20 && codes[i] <= 0x3F) {
            paramBuf.writeCharCode(codes[i]);
            i++;
          }
          if (i < codes.length) {
            final finalByte = codes[i];
            _handleCSI(paramBuf.toString(), String.fromCharCode(finalByte));
            i++;
          }
          continue;
        } else if (next == 0x5D) {
          // OSC: ESC ] ... (BEL or ESC \)
          i += 2;
          while (i < codes.length) {
            if (codes[i] == 0x07) {
              i++;
              break;
            }
            if (codes[i] == 0x1B &&
                i + 1 < codes.length &&
                codes[i + 1] == 0x5C) {
              i += 2;
              break;
            }
            i++;
          }
          continue;
        } else if (next == 0x28 || next == 0x29) {
          // Character set designation ESC ( X / ESC ) X
          i += 3;
          continue;
        } else {
          // Two-byte ESC sequence (e.g., ESC =, ESC >, ESC M)
          i += 2;
          continue;
        }
      }

      if (c == 0x0D) {
        // Carriage return
        _col = 0;
      } else if (c == 0x0A) {
        // Line feed
        _row++;
        _ensureRow(_row);
      } else if (c == 0x08 || c == 0x7F) {
        // Backspace / DEL
        if (_col > 0) _col--;
      } else if (c == 0x09) {
        // Tab
        final nextStop = ((_col ~/ 8) + 1) * 8;
        while (_col < nextStop) {
          _putChar(' ');
        }
      } else if (c >= 0x20) {
        _putChar(String.fromCharCode(c));
      }
      // All other non-printable control chars (BEL 0x07, NUL, etc.) are ignored
      i++;
    }
  }

  void _handleCSI(String params, String cmd) {
    if (params.startsWith('?')) return; // DEC private modes (cursor, paste, etc.)
    final parts = params.isEmpty
        ? const <int>[]
        : params.split(';').map((s) => int.tryParse(s) ?? 0).toList();
    int arg(int idx, int def) =>
        idx < parts.length && parts[idx] > 0 ? parts[idx] : def;

    _ensureRow(_row);
    switch (cmd) {
      case 'K': // Erase in line
        final mode = parts.isEmpty ? 0 : parts.first;
        final line = _lines[_row];
        if (mode == 0) {
          if (_col < line.length) line.removeRange(_col, line.length);
        } else if (mode == 1) {
          for (var j = 0; j < _col && j < line.length; j++) {
            line[j] = ' ';
          }
        } else if (mode == 2) {
          line.clear();
        }
      case 'J': // Erase in display
        final mode = parts.isEmpty ? 0 : parts.first;
        if (mode == 2 || mode == 3) {
          _lines
            ..clear()
            ..add(<String>[]);
          _row = 0;
          _col = 0;
        }
      case 'H':
      case 'f': // Cursor position
        final r = arg(0, 1) - 1;
        final c = arg(1, 1) - 1;
        _row = r.clamp(0, 5000);
        _col = c.clamp(0, 1000);
        _ensureRow(_row);
      case 'A': // Cursor up
        _row = (_row - arg(0, 1)).clamp(0, 5000);
      case 'B': // Cursor down
        _row = (_row + arg(0, 1)).clamp(0, 5000);
        _ensureRow(_row);
      case 'C': // Cursor forward
        _col = (_col + arg(0, 1)).clamp(0, 1000);
      case 'D': // Cursor back
        _col = (_col - arg(0, 1)).clamp(0, 1000);
      case 'G': // Cursor horizontal absolute
        _col = (arg(0, 1) - 1).clamp(0, 1000);
      case 'P': // Delete characters
        final line = _lines[_row];
        final n = arg(0, 1);
        if (_col < line.length) {
          final end = (_col + n).clamp(0, line.length);
          line.removeRange(_col, end);
        }
      case '@': // Insert blank characters
        final line = _lines[_row];
        final n = arg(0, 1);
        while (line.length < _col) {
          line.add(' ');
        }
        line.insertAll(_col, List<String>.filled(n, ' '));
    }
  }

  String render() {
    var lastNonEmpty = _lines.length - 1;
    while (lastNonEmpty > 0 && _lines[lastNonEmpty].join().trimRight().isEmpty) {
      lastNonEmpty--;
    }
    return _lines
        .sublist(0, lastNonEmpty + 1)
        .map((l) => l.join().trimRight())
        .join('\n');
  }
}
