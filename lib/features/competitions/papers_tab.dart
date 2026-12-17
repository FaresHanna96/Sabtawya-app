import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/services/competition_board.dart';
import 'competition_actions.dart';
import 'competition_detail_screen.dart';
import 'competition_form_screen.dart';
import 'competition_plan_notes.dart';
import 'missing_children_screen.dart';

/// Opens [paper]'s marks; in a past year, only who handed it in.
Future<void> openPaper(
  BuildContext context, {
  required AttendanceYear year,
  required Competition paper,
  required CompetitionBoard board,
  required bool canEdit,
}) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => canEdit
            ? CompetitionDetailScreen(competition: paper)
            : MissingChildrenScreen(
                year: year, paper: paper, board: board, canEdit: false),
      ),
    );

/// «الأجزاء»: one مسابقة's papers by stage, and adding to them.
class PapersTab extends StatefulWidget {
  const PapersTab({
    super.key,
    required this.board,
    required this.canEdit,
    required this.onRefresh,
    required this.onPaper,
    required this.onNewStage,
  });

  final CompetitionBoard board;

  /// False for a past year.
  final bool canEdit;
  final Future<void> Function() onRefresh;
  final ValueChanged<Competition> onPaper;
  final VoidCallback onNewStage;

  @override
  State<PapersTab> createState() => _PapersTabState();
}

class _PapersTabState extends State<PapersTab>
    with AutomaticKeepAliveClientMixin {
  /// Stages opened or closed by hand.
  final _open = <String, bool>{};

  @override
  bool get wantKeepAlive => true;

  CompetitionBoard get _board => widget.board;

  void _add(CompetitionStage stage) {
    if (!Ui.requireOnline(context)) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            CompetitionFormScreen(yearId: stage.yearId, stageId: stage.id),
      ),
    );
  }

  List<CompetitionMenuItem> _menu(CompetitionStage stage) => [
        (
          Icons.edit_outlined,
          AppStrings.rename,
          () => renameStage(context, stage),
        ),
        if (_board.countedIn(stage.id).isEmpty)
          (
            Icons.delete_outline,
            AppStrings.deleteStage,
            () => deleteStage(context, stage),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final stages = _board.stages;
    final next = widget.canEdit ? _board.next : null;
    final counted = _board.countedIn(null);
    final openByItself = {
      if (next != null) next.stageId,
      if (counted.isNotEmpty) counted.last.stageId,
      if (next == null && counted.isEmpty) stages.firstOrNull?.id,
    };
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          for (final stage in stages) ...[
            _stageCard(
                stage, _open[stage.id] ?? openByItself.contains(stage.id)),
            const SizedBox(height: 10),
          ],
          if (widget.canEdit)
            OutlinedButton.icon(
              onPressed: () {
                if (Ui.requireOnline(context)) widget.onNewStage();
              },
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.competitionNewStage),
            ),
        ],
      ),
    );
  }

  Widget _stageCard(CompetitionStage stage, bool open) => StageCard(
        key: ValueKey(stage.id),
        stage: stage,
        papers: _board.papersOf(stage.id),
        open: open,
        onToggle: () => setState(() => _open[stage.id] = !open),
        menu: widget.canEdit
            ? CompetitionMenu(items: () => _menu(stage))
            : null,
        children: [
          for (final p in _board.papersOf(stage.id))
            PaperRow(
              key: ValueKey(p.id),
              paper: p,
              handedIn: _board.hasMarks(p.id) ? _board.handedIn(p.id) : null,
              children: _board.children.length,
              onTap: () => widget.onPaper(p),
            ),
          if (widget.canEdit)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => _add(stage),
                icon: const Icon(Icons.add, size: 20),
                label: const Text(AppStrings.competitionInStage),
              ),
            ),
        ],
      );
}

/// «النهارده», «السبت الجاي» or «مستنية الدرجات» (its day is gone), for a paper
/// without marks. Null when it is further away.
String? paperWhen(DateTime date) {
  final today = AppDateUtils.dateOnly(DateTime.now());
  final day = AppDateUtils.dateOnly(date);
  if (day == today) return AppStrings.competitionToday;
  if (day.isBefore(today)) return AppStrings.competitionAwaitingMarks;
  return day == AppDateUtils.nextSaturday(today)
      ? AppStrings.competitionThisSaturday
      : null;
}

/// One stage: its name, dates and, when open, its papers.
class StageCard extends StatelessWidget {
  const StageCard({
    super.key,
    required this.stage,
    required this.papers,
    required this.open,
    required this.onToggle,
    required this.menu,
    required this.children,
  });

  final CompetitionStage stage;
  final List<Competition> papers;
  final bool open;
  final VoidCallback onToggle;
  final Widget? menu;
  final List<Widget> children;

  String get _summary => [
        AppStrings.papersCountLabel(papers.length),
        if (papers.length == 1) dayMonth(papers.single.weekDate),
        if (papers.length > 1)
          AppStrings.competitionsFromTo(
              dayMonth(papers.first.weekDate), dayMonth(papers.last.weekDate)),
      ].join(' • ');

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stage.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          _summary,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.muted,
                  ),
                  menu ?? const SizedBox(width: 12),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
        ],
      ),
    );
  }
}

class PaperRow extends StatelessWidget {
  const PaperRow({
    super.key,
    required this.paper,
    required this.handedIn,
    required this.children,
    required this.onTap,
  });

  final Competition paper;

  /// Null while nobody has a mark in it.
  final int? handedIn;

  /// How many children there are in all.
  final int children;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = handedIn;
    final line = count == null
        ? paperWhen(paper.weekDate)
        : AppStrings.competitionHandedIn(count, children);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            DateCube(
              date: paper.weekDate,
              color: count == null ? AppColors.navy : AppColors.olive,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    paper.title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  if (line != null)
                    Text(
                      line,
                      style:
                          const TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  if (count != null) ...[
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: children == 0 ? 0 : count / children,
                        minHeight: 5,
                        color: AppColors.olive,
                        backgroundColor:
                            AppColors.olive.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
