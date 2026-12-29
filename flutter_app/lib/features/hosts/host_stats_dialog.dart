import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';

Future<void> showHostStatsDialog(
  BuildContext context, {
  required NeoAccessController controller,
  required HostItem host,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => HostStatsDialog(controller: controller, host: host),
  );
}

class HostStatsDialog extends StatefulWidget {
  const HostStatsDialog({
    super.key,
    required this.controller,
    required this.host,
  });

  final NeoAccessController controller;
  final HostItem host;

  @override
  State<HostStatsDialog> createState() => _HostStatsDialogState();
}

class _HostStatsDialogState extends State<HostStatsDialog> {
  bool _loading = true;
  ServerStats? _stats;
  String? _error;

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
      final res = await widget.controller.api.fetchHostStats(widget.host.id);
      widget.controller.recordReachability(
        widget.host.id,
        res.reachable,
        res.latencyMs,
      );
      if (mounted) setState(() => _stats = res);
    } catch (e) {
      widget.controller.recordReachability(widget.host.id, false, 0);
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const tb = 1024 * 1024 * 1024 * 1024;
    const gb = 1024 * 1024 * 1024;
    const mb = 1024 * 1024;
    if (bytes >= tb) return '${(bytes / tb).toStringAsFixed(2)} TB';
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
    return '${(bytes / mb).toStringAsFixed(0)} MB';
  }

  Color _barColor(NeoLabsPalette p, double pct) {
    if (pct >= 90) return p.danger;
    if (pct >= 75) return p.warning;
    return p.accent;
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final s = _stats;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  ProtocolBadge(protocol: widget.host.protocol, compact: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          widget.host.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: neoSectionTitleStyle(p).copyWith(fontSize: 17),
                        ),
                        Text(
                          widget.host.addressDisplay,
                          style: TextStyle(
                            fontFamily: kNeoFontMono,
                            package: kNeoFontPackage,
                            fontSize: 12,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (s != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (s.reachable ? p.success : p.danger)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(NeoRadius.pill),
                        border: Border.all(
                          color: (s.reachable ? p.success : p.danger)
                              .withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: s.reachable ? p.success : p.danger,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            s.reachable
                                ? '${s.latencyMs} ms'
                                : t.hostsTestFailed,
                            style: TextStyle(
                              fontFamily: kNeoFontMono,
                              package: kNeoFontPackage,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: s.reachable ? p.success : p.danger,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: t.commonRefresh,
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 34),
                  child: Column(
                    children: <Widget>[
                      const CircularProgressIndicator(strokeWidth: 2),
                      const SizedBox(height: 14),
                      Text(
                        t.statsLoading,
                        style: TextStyle(fontSize: 13, color: p.textSecondary),
                      ),
                    ],
                  ),
                )
              else if (_error != null || (s != null && !s.reachable))
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.danger.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(NeoRadius.card),
                        border: Border.all(
                          color: p.danger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(
                            Icons.error_outline_rounded,
                            color: p.danger,
                            size: 19,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error ??
                                  (s?.error.isNotEmpty == true
                                      ? s!.error
                                      : t.hostsTestFailed),
                              style: TextStyle(
                                fontSize: 13,
                                color: p.danger,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.controller.canWakeHost(widget.host)) ...<Widget>[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: () async {
                            try {
                              await widget.controller.wakeHost(widget.host);
                              if (context.mounted) {
                                showNeoToast(
                                  context,
                                  t.hostsWakeSent(widget.host.name),
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                showNeoToast(
                                  context,
                                  e.toString(),
                                  isError: true,
                                );
                              }
                            }
                          },
                          icon: const Icon(
                            Icons.power_settings_new_rounded,
                            size: 17,
                          ),
                          label: Text(t.hostsWakeButton),
                        ),
                      ),
                    ],
                  ],
                )
              else if (s != null) ...<Widget>[
                if (s.os.isNotEmpty || s.osVersion.isNotEmpty) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: p.bgTertiary,
                      borderRadius: BorderRadius.circular(NeoRadius.control),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          _osIcon(s.os),
                          size: 17,
                          color: p.accent,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            <String>{
                              if (s.os.isNotEmpty) s.os,
                              if (s.osVersion.isNotEmpty) s.osVersion,
                            }.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        if (s.uptime.isNotEmpty)
                          Text(
                            '${t.statsUptime}: ${s.uptime}',
                            style: TextStyle(
                              fontFamily: kNeoFontMono,
                              package: kNeoFontPackage,
                              fontSize: 11.5,
                              color: p.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (s.cpuPercent != null ||
                    s.memPercent != null ||
                    s.diskPercent != null) ...<Widget>[
                  if (s.cpuPercent != null) ...<Widget>[
                    _UsageMetricRow(
                      icon: Icons.memory_rounded,
                      label: t.statsCpu,
                      percent: s.cpuPercent!,
                      detail: s.cpuCores > 0 ? t.statsCores(s.cpuCores) : '',
                      barColor: _barColor(p, s.cpuPercent!),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (s.memPercent != null) ...<Widget>[
                    _UsageMetricRow(
                      icon: Icons.sd_storage_outlined,
                      label: t.statsMemory,
                      percent: s.memPercent!,
                      detail:
                          '${_fmtBytes(s.memUsedBytes)} / ${_fmtBytes(s.memTotalBytes)}',
                      barColor: _barColor(p, s.memPercent!),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (s.diskPercent != null) ...<Widget>[
                    _UsageMetricRow(
                      icon: Icons.storage_rounded,
                      label: t.statsDisk,
                      percent: s.diskPercent!,
                      detail:
                          '${_fmtBytes(s.diskUsedBytes)} / ${_fmtBytes(s.diskTotalBytes)}',
                      barColor: _barColor(p, s.diskPercent!),
                    ),
                    const SizedBox(height: 12),
                  ],
                ] else if (s.note.isNotEmpty) ...<Widget>[
                  Text(
                    t.statsTcpOnlyNote,
                    style: TextStyle(
                      fontSize: 13,
                      color: p.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (s.loadAvg.isNotEmpty || s.guestsTotal > 0)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: <Widget>[
                      if (s.loadAvg.isNotEmpty)
                        _StatPill(label: t.statsLoad, value: s.loadAvg),
                      if (s.guestsTotal > 0)
                        _StatPill(
                          label: t.statsGuests,
                          value: t.statsGuestsActive(
                            s.guestsRunning,
                            s.guestsTotal,
                          ),
                        ),
                    ],
                  ),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(t.commonClose),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.controller.openHostSession(widget.host);
                    },
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: Text(t.commonConnect),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _osIcon(String os) {
    final lower = os.toLowerCase();
    if (lower.contains('mac')) return Icons.laptop_mac_rounded;
    if (lower.contains('win')) return Icons.desktop_windows_rounded;
    if (lower.contains('proxmox')) return Icons.hub_outlined;
    return Icons.dns_outlined;
  }
}

class _UsageMetricRow extends StatelessWidget {
  const _UsageMetricRow({
    required this.icon,
    required this.label,
    required this.percent,
    required this.detail,
    required this.barColor,
  });

  final IconData icon;
  final String label;
  final double percent;
  final String detail;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(NeoRadius.control),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 15, color: p.textMuted),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const Spacer(),
              if (detail.isNotEmpty) ...<Widget>[
                Text(
                  detail,
                  style: TextStyle(
                    fontFamily: kNeoFontMono,
                    package: kNeoFontPackage,
                    fontSize: 11.5,
                    color: p.textMuted,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Text(
                '${percent.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(NeoRadius.pill),
            child: LinearProgressIndicator(
              value: (percent / 100.0).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: p.bgTertiary,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.bgTertiary,
        borderRadius: BorderRadius.circular(NeoRadius.control),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '$label: ',
            style: TextStyle(fontSize: 12, color: p.textMuted),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: kNeoFontMono,
              package: kNeoFontPackage,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
