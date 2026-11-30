import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';

/// «حضور الفصل كل سبت»: a card that says what it opens, with its clock
/// turning back once when it appears (still, with reduced motion).
class ClassHistoryCard extends StatelessWidget {
  const ClassHistoryCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return Semantics(
      button: true,
      label: '${AppStrings.classAttendanceHistory}. '
          '${AppStrings.classAttendanceHistoryHint}',
      excludeSemantics: true,
      child: Bounce(
        onTap: onTap,
        child: _CardFrame(
          color: AppColors.card,
          border: Border.all(color: AppColors.navy.withValues(alpha: 0.12)),
          shadow: true,
          child: Row(
            children: [
              _IconBubble(
                color: AppColors.navy,
                child: TweenAnimationBuilder<double>(
                  // A clock that rewinds: «the Saturdays that went by».
                  tween: Tween(begin: still ? 0 : -1, end: 0),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutBack,
                  builder: (_, turns, child) =>
                      Transform.rotate(angle: turns * 6.283, child: child),
                  child: const Icon(Icons.history_rounded,
                      color: AppColors.navy, size: 24),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: _Texts(
                  title: AppStrings.classAttendanceHistory,
                  hint: AppStrings.classAttendanceHistoryHint,
                  titleColor: AppColors.navy,
                ),
              ),
              const _Nudge(color: AppColors.navy),
            ],
          ),
        ),
      ),
    );
  }
}

/// «ضيف مخدوم جديد للفصل»: a dashed "add here" card, its icon breathing
/// gently so the empty slot invites a tap.
class AddChildCard extends StatelessWidget {
  const AddChildCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const color = AppColors.success;
    return Semantics(
      button: true,
      label: '${AppStrings.addNewChild}. ${AppStrings.addNewChildHint}',
      excludeSemantics: true,
      child: Bounce(
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBorder(color: color.withValues(alpha: 0.55)),
          child: _CardFrame(
            color: AppColors.successTint.withValues(alpha: 0.55),
            child: const Row(
              children: [
                _IconBubble(
                  color: color,
                  filled: true,
                  child: Pulse(
                    minScale: 0.9,
                    maxScale: 1.08,
                    child: Icon(Icons.person_add_alt_1_rounded,
                        color: Colors.white, size: 22),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: _Texts(
                    title: AppStrings.addNewChild,
                    hint: AppStrings.addNewChildHint,
                    titleColor: color,
                  ),
                ),
                Icon(Icons.add_rounded, color: color, size: 26),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardFrame extends StatelessWidget {
  const _CardFrame({
    required this.color,
    required this.child,
    this.border,
    this.shadow = false,
  });

  final Color color;
  final Widget child;
  final BoxBorder? border;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: border,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

class _IconBubble extends StatelessWidget {
  const _IconBubble({
    required this.color,
    required this.child,
    this.filled = false,
  });

  final Color color;
  final Widget child;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.1),
        shape: BoxShape.circle,
      ),
      child: child,
    );
  }
}

class _Texts extends StatelessWidget {
  const _Texts({
    required this.title,
    required this.hint,
    required this.titleColor,
  });

  final String title;
  final String hint;
  final Color titleColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.readable(titleColor),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          hint,
          style: const TextStyle(
            fontSize: 12,
            height: 1.35,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }
}

/// The «go» arrow, swaying a little toward where it leads.
class _Nudge extends StatefulWidget {
  const _Nudge({required this.color});

  final Color color;

  @override
  State<_Nudge> createState() => _NudgeState();
}

class _NudgeState extends State<_Nudge> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Forward is to the left in Arabic.
    final towards =
        Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) => Transform.translate(
        offset: Offset(
            towards * 4 * Curves.easeInOut.transform(_ctrl.value), 0),
        child: child,
      ),
      child: Icon(AppIcons.forward, color: widget.color),
    );
  }
}

/// A dashed rounded outline, the usual sign of "add something here".
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(18),
      ));
    const dash = 7.0;
    const gap = 5.0;
    for (final PathMetric metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}
