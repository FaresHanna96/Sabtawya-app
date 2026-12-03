import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';

/// «متابعة الفصل»: one card, one row per thing that needs a look in this
/// class (this week's follow-up with who follows whom under it, birthdays this
/// month, missing details): what it is, a line on who, and the count. The committed children («أبطال
/// الالتزام») are in the ranking card. A row at zero is left out; with all
/// three at zero nothing shows. A tap opens the matching screen for this
/// class.
class ClassFollowUpStrip extends StatelessWidget {
  const ClassFollowUpStrip({
    super.key,
    required this.absent,
    required this.birthdays,
    required this.missing,
    required this.onAbsent,
    required this.onBirthdays,
    required this.onMissing,
    this.team,
  });

  /// Who follows whom, under the follow-up row. With it the row stays even at
  /// zero.
  final Widget? team;

  final int absent;
  final int birthdays;
  final int missing;
  final VoidCallback onAbsent;
  final VoidCallback onBirthdays;
  final VoidCallback onMissing;

  bool get isEmpty =>
      team == null && absent <= 0 && birthdays <= 0 && missing <= 0;

  @override
  Widget build(BuildContext context) {
    if (isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[
      if (absent > 0 || team != null)
        _Row(
          icon: Icons.phone_in_talk_rounded,
          count: absent,
          label: AppStrings.followThisWeek,
          hint: AppStrings.followThisWeekHint,
          color: AppColors.coral,
          onTap: onAbsent,
        ),
      if (team != null) team!,
      if (birthdays > 0)
        _Row(
          icon: Icons.cake_rounded,
          count: birthdays,
          label: AppStrings.followBirthdays,
          hint: AppStrings.followBirthdaysHint,
          color: AppColors.gold,
          onTap: onBirthdays,
        ),
      if (missing > 0)
        _Row(
          icon: Icons.edit_note_rounded,
          count: missing,
          label: AppStrings.followMissing,
          hint: AppStrings.followMissingHint,
          color: AppColors.sky,
          onTap: onMissing,
        ),
    ];
    return SectionCard(
      title: AppStrings.classFollowUp,
      icon: Icons.notifications_active_outlined,
      accent: AppColors.coral,
      // Same inset as the header, so the title badge, the row icons and the
      // counts all line up on one edge.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            // The team belongs to the follow-up row above it: no line between.
            if (i > 0 && !identical(rows[i], team))
              Divider(
                height: 1,
                indent: 48,
                color: AppColors.navy.withValues(alpha: 0.07),
              ),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.count,
    required this.label,
    required this.hint,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final int count;
  final String label;
  final String hint;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.readable(color);
    return Semantics(
      button: true,
      label: '$label: $count. $hint',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 19, color: ink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        hint,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(AppIcons.forward, size: 20, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
