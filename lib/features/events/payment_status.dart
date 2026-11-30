import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/event.dart';

/// Where a child stands with an activity's money, and how the list and the
/// child's sheet draw it: one colour, one soft background and one icon each.
enum PayState {
  notBooked(AppColors.muted, Color(0xFFEFF1F5), Icons.hourglass_empty_rounded),
  booked(AppColors.skyText, AppColors.skyTint, Icons.bookmark_rounded),
  partial(AppColors.warningText, AppColors.goldTint, Icons.timelapse_rounded),
  paid(AppColors.success, AppColors.successTint, Icons.verified_rounded);

  const PayState(this.color, this.tint, this.icon);

  final Color color;
  final Color tint;
  final IconData icon;

  static PayState of(ChildEventBalance b) => !b.isBooked
      ? notBooked
      : b.remaining <= 0
          ? paid
          : b.isPaid
              ? partial
              : booked;
}

/// The child's first letter in a circle of their state's colours.
class StatusAvatar extends StatelessWidget {
  const StatusAvatar({
    super.key,
    required this.name,
    required this.state,
    this.radius = 20,
  });

  final String name;
  final PayState state;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: radius * 2,
        height: radius * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: state.tint,
          shape: BoxShape.circle,
          border: Border.all(color: state.color.withValues(alpha: 0.25)),
        ),
        child: state == PayState.paid
            ? Icon(Icons.check_rounded, size: radius, color: state.color)
            : Text(
                trimmed.isEmpty ? '؟' : trimmed.characters.first,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: radius * 0.85,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: state.color,
                ),
              ),
      ),
    );
  }
}

/// A rounded label with the state's icon, e.g. «حاجز بدون دفع».
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.state,
    required this.text,
    this.fontSize = 12,
  });

  final PayState state;
  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 3, 10, 3),
      decoration: BoxDecoration(
        color: state.tint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(state.icon, size: fontSize + 2, color: state.color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: fontSize,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: state.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A ring that fills with [value] (0–1) around [child].
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.color,
    required this.child,
    this.size = 64,
    this.stroke = 7,
  });

  final double value;
  final Color color;
  final Widget child;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RingPainter(
        value: value,
        color: color,
        track: AppColors.navy.withValues(alpha: 0.08),
        stroke: stroke,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.color,
    required this.track,
    required this.stroke,
  });

  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 6.2832, false, paint..color = track);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -1.5708,
        6.2832 * value.clamp(0.0, 1.0),
        false,
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}
