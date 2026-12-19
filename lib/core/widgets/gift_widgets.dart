import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// Which children to list by their gift.
enum GiftFilter { all, notYet, received }

/// «الكل ٨٠ · لسه ٧٩ · استلموا الهدية ١»: the counts are the filter.
class GiftFilterBar extends StatelessWidget {
  const GiftFilterBar({
    super.key,
    required this.selected,
    required this.all,
    required this.received,
    required this.onChanged,
  });

  final GiftFilter selected;
  final int all;
  final int received;
  final ValueChanged<GiftFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _option(GiftFilter.all, 4, AppStrings.all, all, AppColors.navy,
            AppColors.navyTint),
        const SizedBox(width: 6),
        _option(GiftFilter.notYet, 4, AppStrings.giftFilterNotYet,
            all - received, AppColors.coralText, AppColors.coralTint),
        const SizedBox(width: 6),
        _option(GiftFilter.received, 6, AppStrings.giftFilterReceived,
            received, AppColors.success, AppColors.successTint),
      ],
    );
  }

  Widget _option(GiftFilter value, int flex, String label, int count,
      Color color, Color tint) {
    final on = value == selected;
    final shape = BorderRadius.circular(14);
    return Expanded(
      flex: flex,
      child: Semantics(
        button: true,
        selected: on,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 44,
          decoration: BoxDecoration(
            color: on ? tint : Colors.white,
            borderRadius: shape,
            border: Border.all(
              width: on ? 1.5 : 1,
              color: on ? color : AppColors.navy.withValues(alpha: 0.12),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: shape,
              onTap: () => onChanged(value),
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
                      fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                      color: on ? color : AppColors.muted,
                    ),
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

/// «استلم الهدية» on green, or «سجّل استلام الهدية» outlined; a tap changes it when
/// [onTap] is set, otherwise it only tells («لسه ما استلمش الهدية»).
class GiftButton extends StatelessWidget {
  const GiftButton({
    super.key,
    required this.received,
    required this.girl,
    this.onTap,
    this.compact = false,
  });

  final bool received;
  final bool girl;

  /// Short words, to sit at the end of a row: «سلّم» / «استلم الهدية» / «لسه».
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = received
        ? AppColors.success
        : onTap == null
            ? AppColors.muted
            : AppColors.navy;
    final shape = BorderRadius.circular(14);
    return Semantics(
      button: onTap != null,
      checked: received,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        height: 44,
        decoration: BoxDecoration(
          color: received
              ? AppColors.successTint
              : onTap == null
                  ? AppColors.surface
                  : Colors.white,
          borderRadius: shape,
          border: Border.all(
            color: received || onTap == null
                ? Colors.transparent
                : AppColors.navy.withValues(alpha: 0.22),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: shape,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      received
                          ? Icons.check_circle_rounded
                          : Icons.card_giftcard_rounded,
                      size: 20,
                      color:
                          received || onTap == null ? color : AppColors.coral,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      received
                          ? AppStrings.giftReceived(girl)
                          : onTap != null
                              ? (compact
                                  ? AppStrings.giftHandOver
                                  : AppStrings.giftMark)
                              : (compact
                                  ? AppStrings.giftNotYetShort
                                  : AppStrings.giftNotReceived(girl)),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
