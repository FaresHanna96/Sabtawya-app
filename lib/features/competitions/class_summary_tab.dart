import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/models/competition.dart';
import '../../data/services/competition_board.dart';
import 'ranking_tab.dart';

/// How many of each class are in each level, and how many handed in each
/// paper, in the year so far or one stage.
class ClassSummaryTab extends StatelessWidget {
  const ClassSummaryTab({
    super.key,
    required this.board,
    required this.stageId,
    required this.onStage,
    required this.onClass,
    required this.onPaper,
    required this.onRefresh,
  });

  final CompetitionBoard board;

  /// Null is the whole year.
  final String? stageId;
  final ValueChanged<String?> onStage;

  /// Opens a class's ranking.
  final ValueChanged<String> onClass;

  /// Opens who hasn't handed a paper in.
  final ValueChanged<Competition> onPaper;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (board.countedIn(null).isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: const NoMarksYet(
            title: AppStrings.noScoresYet, body: AppStrings.noScoresYetBody),
      );
    }
    final papers = board.countedIn(stageId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: StageBar(
              stages: board.stages, chosen: stageId, onChoose: onStage),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: papers.isEmpty
                ? const NoMarksYet(title: AppStrings.competitionNotYet)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                    children: [
                      _levels(),
                      const SizedBox(height: 10),
                      _handedIn(papers),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _levels() {
    final classes = board.classLevels(stageId: stageId);
    int sum(int Function(ClassLevels) of) =>
        classes.fold(0, (total, c) => total + of(c));
    final all = ClassLevels(
      classId: '',
      className: AppStrings.total,
      children: sum((c) => c.children),
      first: sum((c) => c.first),
      second: sum((c) => c.second),
      third: sum((c) => c.third),
      none: sum((c) => c.none),
    );
    return SectionCard(
      title: AppStrings.levelsTitle,
      icon: Icons.military_tech_rounded,
      accent: AppColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LevelsLine(
            start: Text(
              AppStrings.childrenInClass(all.children),
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            cell: (level) => Text(
              level.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.readable(levelColor(level)),
              ),
            ),
          ),
          for (final c in classes) ...[
            const Divider(height: 1),
            ClassLevelsRow(levels: c, onTap: () => onClass(c.classId)),
          ],
          const Divider(height: 1),
          ClassLevelsRow(levels: all),
        ],
      ),
    );
  }

  Widget _handedIn(List<Competition> papers) => SectionCard(
        title: AppStrings.competitionWhoHandedIn,
        icon: Icons.assignment_turned_in_rounded,
        accent: AppColors.olive,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in papers)
              HandedInRow(
                paper: p,
                handedIn: board.handedIn(p.id),
                children: board.children.length,
                onTap: () => onPaper(p),
              ),
          ],
        ),
      );
}

/// The class's side and four equal cells, the same widths in every line.
class _LevelsLine extends StatelessWidget {
  const _LevelsLine({required this.start, required this.cell});

  final Widget start;
  final Widget Function(CompetitionLevel level) cell;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(flex: 5, child: start),
            for (final level in CompetitionLevel.values)
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: cell(level)),
                  ),
                ),
              ),
          ],
        ),
      );
}

class ClassLevelsRow extends StatelessWidget {
  const ClassLevelsRow({super.key, required this.levels, this.onTap});

  final ClassLevels levels;

  /// Null for the total.
  final VoidCallback? onTap;

  int _of(CompetitionLevel level) => switch (level) {
        CompetitionLevel.first => levels.first,
        CompetitionLevel.second => levels.second,
        CompetitionLevel.third => levels.third,
        CompetitionLevel.none => levels.none,
      };

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: _LevelsLine(
          start: Text.rich(
            TextSpan(
              text: levels.className,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
              children: [
                TextSpan(
                  text: '  ${levels.children}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          cell: (level) => Container(
            width: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: levelColor(level).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${_of(level)}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.readable(levelColor(level)),
              ),
            ),
          ),
        ),
      );
}

class HandedInRow extends StatelessWidget {
  const HandedInRow({
    super.key,
    required this.paper,
    required this.handedIn,
    required this.children,
    required this.onTap,
  });

  final Competition paper;
  final int handedIn;

  /// How many children there are in all.
  final int children;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  paper.title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: HandedInBar(handedIn: handedIn, children: children),
              ),
              const SizedBox(width: 8),
              Text(
                AppStrings.competitionOf(handedIn, children),
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      );
}

/// How much of the children handed a paper in.
class HandedInBar extends StatelessWidget {
  const HandedInBar({
    super.key,
    required this.handedIn,
    required this.children,
  });

  final int handedIn;
  final int children;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: children == 0 ? 0 : handedIn / children,
          minHeight: 6,
          color: AppColors.olive,
          backgroundColor: AppColors.olive.withValues(alpha: 0.12),
        ),
      );
}
