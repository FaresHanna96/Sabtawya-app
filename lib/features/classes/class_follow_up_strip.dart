import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../dashboard/needs_attention_strip.dart';
import '../home/more_entries.dart';

/// «متابعة الفصل»: the same three numbers as the admin home's «محتاج متابعة»
/// (محتاجين افتقاد، حضوره في تراجع، بيانات ناقصة) for this class, then who
/// follows whom this week under them, then this month's birthdays as a row.
/// A tile at zero is left out (the absence one stays while the team shows);
/// with nothing at all, nothing shows. A tap opens the matching screen for
/// this class.
class ClassFollowUpStrip extends StatelessWidget {
  const ClassFollowUpStrip({
    super.key,
    required this.absent,
    this.declining = 0,
    required this.birthdays,
    required this.missing,
    required this.onAbsent,
    this.onDeclining,
    required this.onBirthdays,
    required this.onMissing,
    this.team,
    this.footer,
  });

  /// At the foot of the card, under a line (the class's leaderboards). With
  /// it the card always shows.
  final Widget? footer;

  /// Who follows whom, under the tiles. With it the absence tile stays even
  /// at zero.
  final Widget? team;

  final int absent;
  final int declining;
  final int birthdays;
  final int missing;
  final VoidCallback onAbsent;
  final VoidCallback? onDeclining;
  final VoidCallback onBirthdays;
  final VoidCallback onMissing;

  bool get isEmpty =>
      footer == null &&
      team == null &&
      absent <= 0 &&
      declining <= 0 &&
      birthdays <= 0 &&
      missing <= 0;

  @override
  Widget build(BuildContext context) {
    if (isEmpty) return const SizedBox.shrink();
    final tiles = [
      if (absent > 0 || team != null)
        (AttentionTiles.of(MoreCount.absence), absent, onAbsent),
      if (declining > 0 && onDeclining != null)
        (AttentionTiles.of(MoreCount.declining), declining, onDeclining!),
      if (missing > 0)
        (AttentionTiles.of(MoreCount.missingInfo), missing, onMissing),
    ];
    return SectionCard(
      title: AppStrings.classFollowUp,
      icon: Icons.notifications_active_outlined,
      accent: AppColors.coral,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tiles.isNotEmpty) AttentionTiles(tiles: tiles),
          if (team != null) team!,
          if (birthdays > 0) ...[
            if (tiles.isNotEmpty || team != null)
              Divider(
                height: 12,
                color: AppColors.navy.withValues(alpha: 0.07),
              ),
            _Row(
              icon: Icons.cake_rounded,
              count: birthdays,
              label: AppStrings.followBirthdays,
              hint: AppStrings.followBirthdaysHint,
              color: AppColors.gold,
              onTap: onBirthdays,
            ),
          ],
          if (footer != null) ...[
            if (tiles.isNotEmpty || team != null || birthdays > 0)
              Divider(
                height: 20,
                color: AppColors.navy.withValues(alpha: 0.07),
              ),
            footer!,
            const SizedBox(height: 4),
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

/// «ابطال الطايو» and «أبطال الالتزام» for this class: two buttons side by
/// side, in the style of the follow-up tiles.
class ClassChampionsLinks extends StatelessWidget {
  const ClassChampionsLinks({
    super.key,
    required this.onPoints,
    required this.onCommitted,
  });

  final VoidCallback onPoints;
  final VoidCallback onCommitted;

  @override
  Widget build(BuildContext context) {
    Widget link(IconData icon, String label, Color color, VoidCallback onTap) {
      final fg = AppColors.readable(color);
      return Expanded(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: color.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 18, color: fg),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: fg),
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

    return Row(
      children: [
        link(Icons.emoji_events_rounded, AppStrings.classChampions, AppColors.sky,
            onPoints),
        const SizedBox(width: 8),
        link(Icons.local_fire_department_rounded, AppStrings.committedStreak,
            AppColors.success, onCommitted),
      ],
    );
  }
}
