import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import 'models.dart';

/// Official NeoAccess brand mark matching the NeoLabs logo family
/// (NeoLabs / NeoRouter / NeoCloud / NeoRecall): 100x100 rx=22.5 tile in
/// deep slate-teal (#364D52), concentric open orbital arcs in #ECEFE5,
/// centered #ECEFE5 core, and signature #E1B052 gold orbital node.
class NeoAccessBrandMark extends StatelessWidget {
  const NeoAccessBrandMark({super.key, this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _NeoAccessMarkPainter()),
    );
  }
}

class _NeoAccessMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(s * 0.225),
    );
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFF364D52));

    final center = Offset(s * 0.5, s * 0.5);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    // Rotated -42° (complementary to NeoCloud's +42° and NeoLabs/NeoRouter's 0°)
    canvas.rotate(-42 * math.pi / 180);

    final ringPaint = Paint()
      ..color = const Color(0xFFECEFE5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.05
      ..strokeCap = StrokeCap.round;

    // Inner open orbital arc (r = 17/100, dash 78 / circumference ~106.8 -> ~263°)
    final innerRect = Rect.fromCircle(center: Offset.zero, radius: s * 0.17);
    canvas.drawArc(
      innerRect,
      -35 * math.pi / 180,
      263 * math.pi / 180,
      false,
      ringPaint,
    );

    // Outer open orbital arc (r = 30/100, dash 150 / circumference ~188.5 -> ~286°)
    final outerRect = Rect.fromCircle(center: Offset.zero, radius: s * 0.30);
    canvas.drawArc(
      outerRect,
      70 * math.pi / 180,
      286 * math.pi / 180,
      false,
      ringPaint,
    );

    // Centered #ECEFE5 core
    canvas.drawCircle(
      Offset.zero,
      s * 0.07,
      Paint()..color = const Color(0xFFECEFE5),
    );

    // Signature NeoLabs gold orbital node (#E1B052) on the outer ring
    canvas.drawCircle(
      Offset(0, -s * 0.30),
      s * 0.056,
      Paint()..color = const Color(0xFFE1B052),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Protocol pill badge (SSH, VNC, ARD, Proxmox, JetKVM) using palette tokens only.
class ProtocolBadge extends StatelessWidget {
  const ProtocolBadge({
    super.key,
    required this.protocol,
    this.compact = false,
  });

  final HostProtocol protocol;
  final bool compact;

  Color _color(NeoLabsPalette p) {
    switch (protocol) {
      case HostProtocol.ssh:
        return p.accent;
      case HostProtocol.sftp:
        return p.success;
      case HostProtocol.vnc:
      case HostProtocol.ard:
        return p.info;
      case HostProtocol.proxmox:
        return p.warning;
      case HostProtocol.docker:
        return p.info;
      case HostProtocol.jetkvm:
        return p.accentAlt;
    }
  }

  IconData _icon() {
    switch (protocol) {
      case HostProtocol.ssh:
        return Icons.terminal_rounded;
      case HostProtocol.sftp:
        return Icons.folder_outlined;
      case HostProtocol.vnc:
      case HostProtocol.ard:
        return Icons.desktop_windows_outlined;
      case HostProtocol.proxmox:
        return Icons.dns_outlined;
      case HostProtocol.docker:
        return Icons.inventory_2_outlined;
      case HostProtocol.jetkvm:
        return Icons.memory_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final c = _color(p);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(NeoRadius.tag),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(_icon(), size: compact ? 11 : 13, color: c),
          const SizedBox(width: 4),
          Text(
            protocol.shortLabel,
            style: TextStyle(
              fontFamily: kNeoFontMono,
              package: kNeoFontPackage,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}

/// Standard page header matching NeoLabs Control Surface rhythm.
class NeoAccessPageHeader extends StatelessWidget {
  const NeoAccessPageHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.actions = const <Widget>[],
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < NeoBreakpoints.mobile;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              eyebrow.toUpperCase(),
              style: TextStyle(
                fontFamily: kNeoFontMono,
                package: kNeoFontPackage,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(title, style: neoDisplayTitleStyle(p, 26)),
            if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: TextStyle(
                  fontFamily: kNeoFontSans,
                  package: kNeoFontPackage,
                  fontSize: 13.5,
                  color: p.textSecondary,
                ),
              ),
            ],
          ],
        );

        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              titleBlock,
              if (actions.isNotEmpty) ...<Widget>[
                const SizedBox(height: NeoSpacing.sm),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(child: titleBlock),
            if (actions.isNotEmpty) ...<Widget>[
              const SizedBox(width: NeoSpacing.md),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        );
      },
    );
  }
}

/// Reusable empty-state card with crisp CTA.
class NeoAccessEmptyState extends StatelessWidget {
  const NeoAccessEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 44),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(NeoRadius.panel),
        border: Border.all(color: p.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: p.bgTertiary,
              borderRadius: BorderRadius.circular(NeoRadius.card),
              border: Border.all(color: p.border),
            ),
            child: Icon(icon, size: 24, color: p.accent),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: neoSectionTitleStyle(p).copyWith(fontSize: 17),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: kNeoFontSans,
                package: kNeoFontPackage,
                fontSize: 13.5,
                color: p.textSecondary,
                height: 1.45,
              ),
            ),
          ),
          if (action != null) ...<Widget>[
            const SizedBox(height: 20),
            action!,
          ],
        ],
      ),
    );
  }
}

void showNeoToast(BuildContext context, String message, {bool isError = false}) {
  final p = paletteOf(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isError ? p.danger : p.bgCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NeoRadius.control),
        side: BorderSide(color: isError ? p.danger : p.borderLight),
      ),
      content: Text(
        message,
        style: TextStyle(
          fontFamily: kNeoFontSans,
          package: kNeoFontPackage,
          color: isError ? p.onAccent : p.textPrimary,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}
