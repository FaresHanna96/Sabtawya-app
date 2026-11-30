import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';

/// One of the class page's quick actions («حضور كل سبت», «رسالة للأهالي»,
/// «أرقام الأهالي», «مخدوم جديد»): a round icon with a short word under it,
/// no card around it, so a row of them stays light. The icon pops in after
/// the ones before it ([index]) and gives way under the finger.
///
/// [primary] fills the circle with [color] (the one action the page most
/// wants you to take); the others sit on a soft tint of it.
class ClassQuickAction extends StatelessWidget {
  const ClassQuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.semanticLabel,
    this.primary = false,
    this.index = 0,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  /// What a screen reader says, when the short [label] says too little.
  final String? semanticLabel;
  final bool primary;

  /// Its place in the row, so the icons pop in one after another.
  final int index;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final start = (index * 0.15).clamp(0.0, 0.6);
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: Bounce(
        onTap: onTap,
        child: Padding(
          // A generous target: the whole column is the button.
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: still ? 1 : 0, end: 1),
                duration: Duration(milliseconds: still ? 0 : 650),
                curve: Interval(start, 1, curve: Curves.easeOutBack),
                builder: (_, v, child) =>
                    Transform.scale(scale: v, child: child),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: primary ? color : color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: primary ? Colors.white : AppColors.readable(color),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  color:
                      primary ? AppColors.readable(color) : AppColors.navyDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
