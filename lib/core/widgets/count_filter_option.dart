import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// «لسه ٧٩»: a count that is also the filter for the list under it.
class CountFilterOption extends StatelessWidget {
  const CountFilterOption({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.tint,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;

  /// The words and the border when chosen, on [tint].
  final Color color;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(14);
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 44,
        decoration: BoxDecoration(
          color: selected ? tint : Colors.white,
          borderRadius: shape,
          border: Border.all(
            width: selected ? 1.5 : 1,
            color: selected ? color : AppColors.navy.withValues(alpha: 0.12),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: shape,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    text: '$label ',
                    children: [
                      TextSpan(
                        text: '$count',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? color : AppColors.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
