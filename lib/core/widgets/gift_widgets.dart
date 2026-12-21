import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'count_filter_option.dart';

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
          Color color, Color tint) =>
      Expanded(
        flex: flex,
        child: CountFilterOption(
          label: label,
          count: count,
          selected: value == selected,
          color: color,
          tint: tint,
          onTap: () => onChanged(value),
        ),
      );
}

/// «استلم الهدية» in green, or «سجّل استلام الهدية». With [onTap] it stands out
/// as a button, with an undo sign once received; otherwise it is flat and only
/// tells («لسه ما استلمش الهدية»).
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
          color: onTap != null
              ? Colors.white
              : received
                  ? AppColors.successTint
                  : AppColors.surface,
          borderRadius: shape,
          border: Border.all(
            width: onTap == null ? 1 : 1.5,
            color: onTap == null
                ? Colors.transparent
                : color.withValues(alpha: received ? 0.7 : 0.3),
          ),
          boxShadow: [
            if (onTap != null)
              BoxShadow(
                color: color.withValues(alpha: 0.16),
                blurRadius: 5,
                offset: const Offset(0, 2),
              ),
          ],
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
                    if (received && onTap != null) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.undo_rounded,
                        size: 17,
                        color: color.withValues(alpha: 0.75),
                      ),
                    ],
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
