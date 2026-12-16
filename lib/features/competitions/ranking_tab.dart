import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/services/competition_board.dart';

/// Each level's colour, on every page that shows one.
Color levelColor(CompetitionLevel level) => switch (level) {
      CompetitionLevel.first => AppColors.success,
      CompetitionLevel.second => AppColors.sky,
      CompetitionLevel.third => AppColors.gold,
      CompetitionLevel.none => AppColors.muted,
    };

/// «السنة» and the stages, one of them chosen. Long names scroll sideways.
class StageBar extends StatelessWidget {
  const StageBar({
    super.key,
    required this.stages,
    required this.chosen,
    required this.onChoose,
  });

  final List<CompetitionStage> stages;

  /// Null is the whole year.
  final String? chosen;
  final ValueChanged<String?> onChoose;

  /// «المرحلة الأولى» is «الأولى» here: four of them share the width.
  static String _short(String name) {
    const word = '${AppStrings.competitionStage} ';
    return name.startsWith(word) ? name.substring(word.length) : name;
  }

  @override
  Widget build(BuildContext context) {
    final choices = <(String?, String)>[
      (null, AppStrings.competitionYear),
      for (final s in stages) (s.id, _short(s.name)),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (id, label) in choices)
                ConstrainedBox(
                  constraints:
                      BoxConstraints(minWidth: box.maxWidth / choices.length),
                  child: _cell(id, label),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(String? id, String label) {
    final selected = id == chosen;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.navy : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onChoose(id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a tab says when there is nothing to show in it yet.
class NoMarksYet extends StatelessWidget {
  const NoMarksYet({super.key, required this.title, this.body});

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          EmptyState(
              icon: Icons.leaderboard_outlined, title: title, body: body),
        ],
      );
}

/// The children by their total, in the year so far or one stage, all classes
/// or the chosen ones.
class RankingTab extends StatelessWidget {
  const RankingTab({
    super.key,
    required this.board,
    required this.year,
    required this.stageId,
    required this.classIds,
    required this.onStage,
    required this.onClasses,
    required this.onRefresh,
  });

  final CompetitionBoard board;
  final AttendanceYear year;

  /// Null is the whole year.
  final String? stageId;

  /// Empty is every class.
  final Set<String> classIds;
  final ValueChanged<String?> onStage;
  final ValueChanged<Set<String>> onClasses;
  final Future<void> Function() onRefresh;

  /// «السنة لحد دلوقتي: 8 مسابقات من 30، الدرجة من 80»
  String get _summary {
    final counted = board.countedIn(stageId);
    final stage = board.stages.where((s) => s.id == stageId).firstOrNull;
    return AppStrings.competitionRankingLine(
      stage?.name ??
          (year.isCurrent
              ? AppStrings.competitionYearSoFar
              : AppStrings.competitionWholeYear),
      counted.length,
      board.papersOf(stageId).length,
      counted.fold(0, (sum, p) => sum + p.maxMark),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (board.countedIn(null).isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: const NoMarksYet(
            title: AppStrings.noScoresYet, body: AppStrings.noScoresYetBody),
      );
    }
    final held = board.countedIn(stageId).isNotEmpty;
    final rows = board.ranking(stageId: stageId, classIds: classIds);
    final classes = {for (final c in board.children) c.classId: c.className};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: StageBar(
              stages: board.stages, chosen: stageId, onChoose: onStage),
        ),
        if (classes.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ClassFilterChips(
              classes: [
                for (final c in classes.entries)
                  ClassFilterOption(id: c.key, name: c.value),
              ],
              selectedIds: classIds,
              onChanged: onClasses,
            ),
          ),
        if (held)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              _summary,
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: rows.isEmpty
                ? NoMarksYet(
                    title: held
                        ? AppStrings.competitionNoneHandedIn
                        : AppStrings.competitionNotYet)
                : ListView.separated(
                    // Another choice starts from its first place.
                    key: ValueKey((stageId, classIds.join())),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) => FadeSlideIn(
                      index: i,
                      child: RankingRow(row: rows[i]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// One child: a medal or the place, the level, class and papers, the total.
class RankingRow extends StatelessWidget {
  const RankingRow({super.key, required this.row});

  final BoardRow row;

  static const _silver = Color(0xFF8A94A6);
  static const _bronze = Color(0xFFB0703A);

  @override
  Widget build(BuildContext context) {
    final BoardRow(:place, :child, :score) = row;
    final medal = switch (place) {
      1 => AppColors.gold,
      2 => _silver,
      3 => _bronze,
      _ => null,
    };
    final level = score.level ?? CompetitionLevel.none;
    final colour = levelColor(level);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: (medal ?? AppColors.muted).withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: medal == null
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$place',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.muted,
                        ),
                      ),
                    )
                  : Icon(
                      Icons.emoji_events_rounded,
                      color: medal,
                      size: 20,
                      semanticLabel: '$place',
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: colour.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          AppStrings.competitionLevelOf(level.label),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.readable(colour),
                          ),
                        ),
                      ),
                      Text(
                        [
                          child.className,
                          AppStrings.competitionsCountLabel(score.papers),
                        ].join(' • '),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${score.total}',
                  style: const TextStyle(
                    fontSize: 22,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                Text(
                  // Down, not to the nearest: 84.6% must not read as the 85%
                  // of a level it did not reach.
                  '${score.percent.floor()}%',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
