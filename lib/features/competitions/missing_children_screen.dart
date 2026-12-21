import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../state/session_controller.dart';
import 'class_summary_tab.dart';
import 'competition_detail_screen.dart';
import 'hand_in_list.dart';

/// One paper to read: each child's mark in it, or that they have none.
class MissingChildrenScreen extends StatefulWidget {
  const MissingChildrenScreen({
    super.key,
    required this.year,
    required this.paper,
    required this.board,
    required this.canEdit,
    this.classIds = const {},
  });

  final AttendanceYear year;
  final Competition paper;

  /// As the page before this one read it; read again after a change.
  final CompetitionBoard board;
  final bool canEdit;

  /// The classes chosen on the page before; empty is all of them.
  final Set<String> classIds;

  @override
  State<MissingChildrenScreen> createState() => _MissingChildrenScreenState();
}

class _MissingChildrenScreenState extends State<MissingChildrenScreen> {
  late CompetitionBoard? _given = widget.board;

  /// The classes chosen; empty is all of them.
  late Set<String> _classIds = widget.classIds;

  HandInShow _show = HandInShow.all;

  Future<CompetitionBoard> _load() async {
    final given = _given;
    _given = null;
    if (given != null) return given;
    final year = await const CompetitionRepository().year(
      widget.year,
      classIds: context.read<SessionController>().competitionClassIds,
    );
    return year.boardWith(widget.paper);
  }

  void _openMarks() => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CompetitionDetailScreen(
              competition: widget.paper, classIds: _classIds),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.paper.title)),
        body: SafeArea(
          child: AsyncSection<CompetitionBoard>(
            load: _load,
            builder: (context, board, _) => _page(board),
          ),
        ),
      );

  Widget _page(CompetitionBoard board) {
    final paper = widget.paper;
    final marked = board.hasMarks(paper.id);
    final classes = {for (final c in board.children) c.classId: c.className};
    // One left after the class went is not a filter any more.
    final classIds = _classIds.intersection(classes.keys.toSet());
    final missing = board.missing(paper.id, classIds: classIds);
    final handedIn = [
      for (final c in board.children)
        if ((classIds.isEmpty || classIds.contains(c.classId)) &&
            board.markOf(c.id, paper.id) != null)
          c,
    ];
    // Whoever is left comes first.
    final shown = [
      if (_show != HandInShow.some) ...missing,
      if (_show != HandInShow.none) ...handedIn,
    ];
    return HandInList(
      classes: classes,
      shown: marked ? shown : const [],
      header: [
        _Summary(
          paper: paper,
          handedIn: marked ? handedIn.length : null,
          of: handedIn.length + missing.length,
        ),
        if (widget.canEdit) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _openMarks,
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text(AppStrings.competitionEnterMarks),
          ),
        ],
        if (!marked)
          const Padding(
            padding: EdgeInsets.only(top: 32),
            child: EmptyState(
              icon: Icons.edit_note_rounded,
              title: AppStrings.noScoresYet,
              body: AppStrings.competitionPaperNoMarks,
            ),
          )
        else ...[
          const SizedBox(height: 10),
          HandInFilters(
            show: _show,
            none: missing.length,
            some: handedIn.length,
            onShow: (show) => setState(() => _show = show),
            classes: classes,
            classIds: classIds,
            onClasses: (ids) => setState(() => _classIds = ids),
          ),
          if (shown.isEmpty)
            HandInEmpty(
              show: _show,
              nobody: AppStrings.competitionNobodyHandedPaper,
              everyone: AppStrings.competitionAllHandedIn,
            ),
        ],
      ],
      card: (child) {
        final mark = board.markOf(child.id, paper.id);
        return HandInCard(
          child: child,
          colour: mark == null ? AppColors.coral : AppColors.success,
          status: mark == null
              ? AppStrings.giftFilterNotYet
              : AppStrings.marksOf(mark, paper.maxMark),
        );
      },
    );
  }
}

/// The day, how many of the children handed in, and what the paper is out of.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.paper,
    required this.handedIn,
    required this.of,
  });

  final Competition paper;

  /// Null while the paper has no marks.
  final int? handedIn;
  final int of;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              DateCube(date: paper.weekDate, color: AppColors.olive),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (handedIn case final n?)
                      Text(
                        of > 0 && n == of
                            ? AppStrings.competitionAllHandedIn
                            : AppStrings.competitionPaperHandedIn(n, of),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                    Text(
                      AppStrings.competitionOutOf(paper.maxMark),
                      style:
                          const TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                    if (handedIn case final n?) ...[
                      const SizedBox(height: 8),
                      HandedInBar(handedIn: n, children: of),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
