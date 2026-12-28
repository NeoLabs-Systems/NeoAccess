import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import 'models.dart';

/// Geometric NeoAccess emblem matching the NeoLabs flat Control Surface look.
class NeoAccessBrandMark extends StatelessWidget {
  const NeoAccessBrandMark({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.accentMuted,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: p.accent.withValues(alpha: 0.45)),
      ),
      child: Icon(
        Icons.terminal_rounded,
        size: size * 0.56,
        color: p.accent,
      ),
    );
  }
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
      case HostProtocol.vnc:
      case HostProtocol.ard:
        return p.info;
      case HostProtocol.proxmox:
        return p.warning;
      case HostProtocol.jetkvm:
        return p.accentAlt;
    }
  }

  IconData _icon() {
    switch (protocol) {
      case HostProtocol.ssh:
        return Icons.terminal_rounded;
      case HostProtocol.vnc:
      case HostProtocol.ard:
        return Icons.desktop_windows_outlined;
      case HostProtocol.proxmox:
        return Icons.dns_outlined;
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
            protocol.label.toUpperCase(),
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
