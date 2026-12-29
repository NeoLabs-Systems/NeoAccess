import 'dart:async';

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
        builder: (_) => _SessionReplayDialog(detail: detail),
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
  const _SessionReplayDialog({required this.detail});

  final SessionRecordingDetail detail;

  @override
  State<_SessionReplayDialog> createState() => _SessionReplayDialogState();
}

class _SessionReplayDialogState extends State<_SessionReplayDialog> {
  static final RegExp _ansiPattern = RegExp(
    r'\x1B\[[0-?]*[ -/]*[@-~]|\x1B\][^\x07]*\x07',
  );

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
    _startTicker();
  }

  @override
  void dispose() {
    _timer?.cancel();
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
    });
  }

  String _renderedBuffer() {
    final buf = StringBuffer();
    for (final ev in widget.detail.events) {
      if (ev.offsetMs <= _positionMs) {
        buf.write(ev.data.replaceAll(_ansiPattern, ''));
      } else {
        break;
      }
    }
    return buf.toString();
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
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1310),
                  borderRadius: BorderRadius.circular(NeoRadius.card),
                  border: Border.all(color: p.border),
                ),
                child: SingleChildScrollView(
                  reverse: true,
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
