import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/child.dart';
import '../../data/models/competition.dart';
import '../../data/services/competition_board.dart';
import 'hand_in_list.dart';

/// «بالأجزاء / بالمخدومين»: the papers, or what each child handed in of them.
class PapersViewSwitch extends StatelessWidget {
  const PapersViewSwitch({
    super.key,
    required this.byChild,
    required this.onChanged,
  });

  final bool byChild;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.navy.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            _side(
                false, Icons.menu_book_rounded, AppStrings.competitionByPapers),
            _side(true, Icons.groups_rounded, AppStrings.competitionByChildren),
          ],
        ),
      );

  Widget _side(bool value, IconData icon, String label) {
    final selected = value == byChild;
    final colour = selected ? AppColors.navy : AppColors.muted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? Colors.white : Colors.transparent,
          elevation: selected ? 2 : 0,
          shadowColor: AppColors.navy.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onChanged(value),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: colour),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: colour,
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

/// Each child in the whole competition: which of the papers held so far they
/// handed in, and the last one with its day. The fewest come first.
class PapersByChild extends StatefulWidget {
  const PapersByChild({super.key, required this.board, required this.header});

  final CompetitionBoard board;

  /// What stays above the filters.
  final List<Widget> header;

  @override
  State<PapersByChild> createState() => _PapersByChildState();
}

class _PapersByChildState extends State<PapersByChild> {
  HandInShow _show = HandInShow.all;

  /// The classes chosen; empty is all of them.
  Set<String> _classIds = {};

  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    final held = board.countedIn(null);
    final classes = {for (final c in board.children) c.classId: c.className};
    // One left after the class went is not a filter any more.
    final classIds = _classIds.intersection(classes.keys.toSet());
    final papers = {
      for (final c in board.children)
        if (classIds.isEmpty || classIds.contains(c.classId))
          c: board.scoreOf(c.id).papers,
    };
    final none = papers.values.where((n) => n == 0).length;
    // By name among equals, as the board has them.
    final shown = [
      for (var n = 0; n <= held.length; n++)
        for (final MapEntry(key: child, value: count) in papers.entries)
          if (count == n &&
              (_show == HandInShow.all ||
                  (n == 0) == (_show == HandInShow.none)))
            child,
    ];
    return HandInList(
      classes: classes,
      shown: shown,
      header: [
        ...widget.header,
        const SizedBox(height: 10),
        HandInFilters(
          show: _show,
          none: none,
          some: papers.length - none,
          onShow: (show) => setState(() => _show = show),
          classes: classes,
          classIds: classIds,
          onClasses: (ids) => setState(() => _classIds = ids),
        ),
        if (shown.isEmpty)
          HandInEmpty(
            show: _show,
            nobody: AppStrings.competitionNobodyHandedIn,
            everyone: AppStrings.competitionAllHandedSome,
          ),
      ],
      card: (child) => _card(child, papers[child]!, held),
    );
  }

  Widget _card(BoardChild child, int count, List<Competition> held) {
    final board = widget.board;
    final last = board.lastHandedIn(child.id);
    final colour = count == 0
        ? AppColors.coral
        : count == held.length
            ? AppColors.success
            : AppColors.gold;
    return HandInCard(
      child: child,
      colour: colour,
      status: AppStrings.competitionOf(count, held.length),
      details: [
        const SizedBox(height: 8),
        // One block for each paper by its day, filled when handed in.
        Row(
          children: [
            for (final (i, p) in held.indexed) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: board.markOf(child.id, p.id) == null
                        ? colour.withValues(alpha: 0.16)
                        : colour,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              last == null
                  ? Icons.hourglass_bottom_rounded
                  : Icons.history_rounded,
              size: 16,
              color: AppColors.muted,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                last == null
                    ? AppStrings.competitionHandedNone(
                        girl: child.gender == Gender.girl)
                    : AppStrings.competitionLastHandedIn(
                        last.title,
                        '${last.weekDate.day} '
                        '${AppDateUtils.monthName(last.weekDate.month)}',
                      ),
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
