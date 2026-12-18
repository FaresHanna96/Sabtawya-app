import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/class_group_header.dart';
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

/// «كل المراحل» and each stage, one of them chosen. A stage without marks yet
/// is grey. Long names scroll sideways.
class StageBar extends StatelessWidget {
  const StageBar({
    super.key,
    required this.board,
    required this.chosen,
    required this.onChoose,
    this.showAll = true,
    this.locks = false,
  });

  final CompetitionBoard board;

  /// Null is all of them.
  final String? chosen;

  /// Whether «كل المراحل» is offered.
  final bool showAll;

  /// A lock on each stage closed by «قفل المرحلة».
  final bool locks;
  final ValueChanged<String?> onChoose;

  /// «المرحلة الأولى» on two lines: four of them share the width.
  static (String?, String) _lines(String name) {
    const word = AppStrings.competitionStage;
    return name.startsWith('$word ')
        ? (word, name.substring(word.length + 1))
        : (null, name);
  }

  @override
  Widget build(BuildContext context) {
    final cells = [
      if (showAll)
        _cell(null, (AppStrings.competitionAllOf, AppStrings.competitionAll)),
      for (final s in board.stages)
        _cell(s.id, _lines(s.name), locked: locks && s.isClosed),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final cell in cells)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        minWidth: box.maxWidth / cells.length, minHeight: 50),
                    child: cell,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(String? id, (String?, String) lines, {bool locked = false}) {
    final (top, name) = lines;
    final selected = id == chosen;
    final colour =
        board.countedIn(id).isEmpty ? AppColors.muted : AppColors.navy;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? Colors.white : Colors.transparent,
        elevation: selected ? 2 : 0,
        shadowColor: AppColors.navy.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onChoose(id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (top != null || locked)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (locked)
                        const Padding(
                          padding: EdgeInsetsDirectional.only(end: 3),
                          child: Icon(Icons.lock_rounded,
                              size: 11, color: AppColors.success),
                        ),
                      if (top != null)
                        Text(
                          top,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.muted),
                        ),
                    ],
                  ),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: colour,
                  ),
                ),
              ],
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

/// «الكل» and each level with how many are in it, one of them chosen.
class LevelBar extends StatelessWidget {
  const LevelBar({
    super.key,
    required this.counts,
    required this.chosen,
    required this.onChoose,
  });

  final Map<CompetitionLevel, int> counts;

  /// Null is all of them.
  final CompetitionLevel? chosen;
  final ValueChanged<CompetitionLevel?> onChoose;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final level in [null, ...CompetitionLevel.values])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: _chip(context, level),
              ),
          ],
        ),
      );

  Widget _chip(BuildContext context, CompetitionLevel? level) {
    final count = level == null
        ? counts.values.fold(0, (sum, n) => sum + n)
        : counts[level] ?? 0;
    final selected = level == chosen;
    final colour = level == null ? AppColors.navy : levelColor(level);
    // «مستوى اول» on two lines: they all fit a phone's width.
    final (top, name) = switch (level) {
      null => (null, AppStrings.all),
      CompetitionLevel.none => (level.label, AppStrings.competitionLevelWord),
      _ => (AppStrings.competitionLevelWord, level.label),
    };
    return ChoiceChip(
      label: SizedBox(
        height: MediaQuery.textScalerOf(context).scale(38),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (top != null)
              Text(top, style: const TextStyle(fontSize: 11, height: 1.3)),
            Text('$name ($count)', style: const TextStyle(height: 1.4)),
          ],
        ),
      ),
      labelStyle: TextStyle(
        fontFamily: AppTheme.fontFamily,
        fontSize: 13,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        color: count == 0 ? AppColors.muted : AppColors.readable(colour),
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      showCheckmark: false,
      selected: selected,
      selectedColor: colour.withValues(alpha: 0.18),
      side: BorderSide(
          color: selected ? colour : AppColors.navy.withValues(alpha: 0.12)),
      onSelected:
          count == 0 && !selected ? null : (_) => onChoose(level),
    );
  }
}

/// The children by their total under each level, in all of it so far or one
/// stage, all classes or the chosen ones, every level or one.
class RankingTab extends StatelessWidget {
  const RankingTab({
    super.key,
    required this.board,
    required this.year,
    required this.stageId,
    required this.classIds,
    required this.level,
    required this.onStage,
    required this.onClasses,
    required this.onLevel,
    required this.onRefresh,
  });

  final CompetitionBoard board;
  final AttendanceYear year;

  /// Null is all of them.
  final String? stageId;

  /// Empty is every class.
  final Set<String> classIds;

  /// Null is every level.
  final CompetitionLevel? level;
  final ValueChanged<String?> onStage;
  final ValueChanged<Set<String>> onClasses;
  final ValueChanged<CompetitionLevel?> onLevel;
  final Future<void> Function() onRefresh;

  /// «المسابقة لحد دلوقتي: 8 أجزاء من 30، الدرجة من 80»
  String get _summary {
    final counted = board.countedIn(stageId);
    final stage = board.stages.where((s) => s.id == stageId).firstOrNull;
    return AppStrings.competitionRankingLine(
      stage?.name ??
          (year.isCurrent
              ? AppStrings.competitionSoFar
              : AppStrings.competitionWhole),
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
    final byLevel = <CompetitionLevel, List<BoardRow>>{};
    for (final r in rows) {
      (byLevel[r.score.level ?? CompetitionLevel.none] ??= []).add(r);
    }
    // A level's name, then its children.
    final shown = <Object>[
      for (final l in CompetitionLevel.values)
        if ((level == null || level == l) && byLevel[l] != null) ...[
          l,
          ...byLevel[l]!,
        ],
    ];
    final classes = {for (final c in board.children) c.classId: c.className};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child:
              StageBar(board: board, chosen: stageId, onChoose: onStage),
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
        if (rows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: LevelBar(
              counts: {for (final e in byLevel.entries) e.key: e.value.length},
              chosen: level,
              onChoose: onLevel,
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
            child: shown.isEmpty
                ? NoMarksYet(
                    title: !held
                        ? AppStrings.noScoresYet
                        : rows.isEmpty
                            ? AppStrings.competitionNoneHandedIn
                            : AppStrings.competitionNobodyInLevel)
                : ListView.separated(
                    // Another choice starts from its first place.
                    key: ValueKey((stageId, classIds.join(), level)),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) => FadeSlideIn(
                      index: i,
                      child: switch (shown[i]) {
                        final CompetitionLevel l => ClassGroupHeader(
                            name: AppStrings.competitionLevelOf(l.label),
                            count: byLevel[l]!.length,
                            accent: levelColor(l),
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                          ),
                        final BoardRow row => RankingRow(row: row),
                        _ => const SizedBox.shrink(),
                      },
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
                          AppStrings.papersCountLabel(score.papers),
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
