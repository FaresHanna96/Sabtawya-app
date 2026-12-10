import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';

/// The servants, the Saturdays held and the preps waiting, over the admin's
/// list. The first two only read; the preps look like the button they are.
class ServantStatsHeader extends StatelessWidget {
  const ServantStatsHeader({
    super.key,
    required this.totalServants,
    required this.totalSessions,
    required this.totalPending,
    required this.onPendingTap,
  });

  final int totalServants;
  final int totalSessions;
  final int totalPending;
  final VoidCallback onPendingTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Stat(
              icon: Icons.people_outline,
              value: '$totalServants',
              label: AppStrings.statServants,
            ),
          ),
          Container(
            width: 1,
            height: 48,
            color: Colors.white.withValues(alpha: 0.2),
          ),
          Expanded(
            child: _Stat(
              icon: Icons.calendar_month_outlined,
              value: '$totalSessions',
              label: AppStrings.statSaturdays,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _PendingButton(count: totalPending, onTap: onPendingTap),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.value,
    required this.label,
    this.color = Colors.white,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color.withValues(alpha: 0.85)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              // Soft on the navy; full on the white card, where it would fade.
              color:
                  color == Colors.white ? color.withValues(alpha: 0.8) : color,
            ),
          ),
        ],
      );
}

/// «قيد المراجعة»: a raised white card with «راجعها» while preps wait, a quiet
/// outlined one with «عرض الكل» when none do. Both open every prep.
class _PendingButton extends StatelessWidget {
  const _PendingButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final waiting = count > 0;
    return Semantics(
      button: true,
      child: Material(
        color: waiting ? Colors.white : Colors.white.withValues(alpha: 0.12),
        elevation: waiting ? 2 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: Colors.white.withValues(alpha: waiting ? 1 : 0.45),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Stat(
                  icon: Icons.hourglass_empty_outlined,
                  value: '$count',
                  label: AppStrings.prepPending,
                  color: waiting ? AppColors.warningText : Colors.white,
                ),
                const SizedBox(height: 6),
                _Action(
                  label: waiting ? AppStrings.prepsReview : AppStrings.seeAll,
                  filled: waiting,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a tap does, with the arrow the app's other links have.
class _Action extends StatelessWidget {
  const _Action({required this.label, required this.filled});

  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 6, 2),
        decoration: BoxDecoration(
          color: filled ? AppColors.navy : Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(20),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const Icon(AppIcons.forward, size: 16, color: Colors.white),
            ],
          ),
        ),
      );
}
