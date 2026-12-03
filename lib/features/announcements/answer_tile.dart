import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The icon and colour of a «تأكيد حضور» answer, by its position.
(IconData, Color) rsvpLook(int i) => switch (i) {
      0 => (Icons.check_circle_rounded, AppColors.success),
      1 => (Icons.cancel_rounded, AppColors.danger),
      _ => (Icons.help_rounded, AppColors.gold),
    };

/// One answer to tap: a big row with its name, how many chose it, and a bar
/// showing that share. The chosen one is filled and ticked.
class AnswerTile extends StatelessWidget {
  const AnswerTile({
    super.key,
    required this.label,
    required this.count,
    required this.total,
    required this.chosen,
    required this.onTap,
    this.icon,
    this.color = AppColors.navy,
  });

  final String label;
  final int count;

  /// All the answers, for the bar.
  final int total;
  final bool chosen;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: chosen,
        child: Material(
          color: color.withValues(alpha: chosen ? 0.14 : 0.04),
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: color.withValues(alpha: chosen ? 1 : 0.18),
              width: chosen ? 1.8 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        chosen
                            ? Icons.check_circle_rounded
                            : icon ?? Icons.radio_button_unchecked_rounded,
                        size: 22,
                        color: color,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight:
                                chosen ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : count / total,
                      minHeight: 4,
                      color: color,
                      backgroundColor: color.withValues(alpha: 0.12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
