import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/services/competition_board.dart';
import 'competition_actions.dart';
import 'competition_detail_screen.dart';
import 'competition_form_screen.dart';
import 'competition_plan_notes.dart';
import 'missing_children_screen.dart';
import 'papers_by_child.dart';

/// Opens [paper]'s marks; in a past year, only who handed it in.
Future<void> openPaper(
  BuildContext context, {
  required AttendanceYear year,
  required Competition paper,
  required CompetitionBoard board,
  required bool canEdit,
  Set<String> classIds = const {},
}) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => canEdit
            ? CompetitionDetailScreen(competition: paper, classIds: classIds)
            : MissingChildrenScreen(
                year: year,
                paper: paper,
                board: board,
                canEdit: false,
                classIds: classIds),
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
    required this.onGifts,
  });

  final CompetitionBoard board;

  /// False for a past year.
  final bool canEdit;
  final Future<void> Function() onRefresh;

  /// With the classes chosen; empty is all of them.
  final void Function(Competition paper, Set<String> classIds) onPaper;
  final VoidCallback onNewStage;

  /// Opens «الهدايا» on a closed stage.
  final ValueChanged<CompetitionStage> onGifts;

  @override
  State<PapersTab> createState() => _PapersTabState();
}

class _PapersTabState extends State<PapersTab>
    with AutomaticKeepAliveClientMixin {
  /// Stages opened or closed by hand.
  final _open = <String, bool>{};

  /// What each child handed in, not the papers.
  bool _byChild = false;

  /// The classes counted in both; empty is all of them.
  Set<String> _chosen = {};

  Map<String, String> get _classes =>
      {for (final c in _board.children) c.classId: c.className};

  /// Without a class that went since it was chosen.
  Set<String> get _classIds => _chosen.intersection(_classes.keys.toSet());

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
        if (stage.isClosed)
          (
            Icons.lock_open_rounded,
            AppStrings.competitionReopenStage,
            () => setStageClosed(context, stage, closed: false),
          )
        else if (_board.countedIn(stage.id).isNotEmpty)
          (
            Icons.lock_rounded,
            AppStrings.competitionCloseStage,
            () => setStageClosed(context, stage, closed: true),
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
    final classes = _classes;
    final classIds = _classIds;
    final top = [
      if (stages.isNotEmpty)
        _Progress(
          held: counted.length,
          total: _board.papersOf(null).length,
        ),
      if (counted.isNotEmpty) ...[
        const SizedBox(height: 10),
        PapersViewSwitch(
          byChild: _byChild,
          onChanged: (byChild) => setState(() => _byChild = byChild),
        ),
        // Only for whoever reads several: a خادم of one class has no choice.
        if (classes.length > 1) ...[
          const SizedBox(height: 10),
          ClassFilterChips(
            classes: [
              for (final c in classes.entries)
                ClassFilterOption(id: c.key, name: c.value),
            ],
            selectedIds: classIds,
            onChanged: (ids) => setState(() => _chosen = ids),
          ),
        ],
      ],
    ];
    if (_byChild && counted.isNotEmpty) {
      return RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: PapersByChild(
          board: _board,
          classIds: classIds,
          header: top,
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          ...top,
          if (top.isNotEmpty) const SizedBox(height: 12),
          for (final (i, stage) in stages.indexed) ...[
            _stageCard(stage, i + 1,
                _open[stage.id] ?? openByItself.contains(stage.id),
                current: next?.stageId == stage.id ||
                    (next == null && counted.lastOrNull?.stageId == stage.id),
                classIds: classIds),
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

  Widget _stageCard(CompetitionStage stage, int number, bool open,
          {required bool current, required Set<String> classIds}) =>
      StageCard(
        key: ValueKey(stage.id),
        stage: stage,
        number: number,
        status: _statusOf(stage, current),
        counted: _board.countedIn(stage.id).length,
        papers: _board.papersOf(stage.id),
        footer: _footer(stage, _statusOf(stage, current)),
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
              handedIn: _board.hasMarks(p.id)
                  ? _board.handedIn(p.id, classIds: classIds)
                  : null,
              children: _board.childrenIn(classIds).length,
              next: p.id == _board.next?.id,
              onTap: () => widget.onPaper(p, classIds),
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

  /// What to do with a stage now: close it once it is over, then give its
  /// gifts. Null while it goes on.
  Widget? _footer(CompetitionStage stage, StageStatus status) {
    if (stage.isClosed) {
      return _StageStrip(
        icon: Icons.lock_rounded,
        colour: AppColors.success,
        tint: AppColors.successTint,
        text: AppStrings.competitionStageClosedHint,
        action: AppStrings.competitionGiveGifts,
        actionIcon: Icons.card_giftcard_rounded,
        onAction: () => widget.onGifts(stage),
      );
    }
    if (status == StageStatus.done && widget.canEdit) {
      return _StageStrip(
        icon: Icons.flag_rounded,
        colour: AppColors.navy,
        tint: AppColors.navyTint,
        text: AppStrings.competitionStageReadyHint,
        action: AppStrings.competitionCloseStage,
        actionIcon: Icons.lock_rounded,
        onAction: () => setStageClosed(context, stage, closed: true),
      );
    }
    return null;
  }

  StageStatus _statusOf(CompetitionStage stage, bool current) {
    if (stage.isClosed) return StageStatus.closed;
    final papers = _board.papersOf(stage.id);
    final held = _board.countedIn(stage.id).length;
    if (papers.isNotEmpty && held == papers.length) return StageStatus.done;
    return current ? StageStatus.now : StageStatus.later;
  }
}

/// How far the مسابقة has gone: «اتسجّلت درجات 6 من 30 جزء» and a bar.
class _Progress extends StatelessWidget {
  const _Progress({required this.held, required this.total});

  final int held;
  final int total;

  @override
  Widget build(BuildContext context) {
    final part = total == 0 ? 0.0 : held / total;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.navyTint,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.emoji_events_rounded,
                color: AppColors.gold, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.competitionProgress(held, total),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: part,
                    minHeight: 8,
                    color: AppColors.navy,
                    backgroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${(part * 100).floor()}%',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}

/// A coloured line on a stage card: what it means, and the one thing to do.
class _StageStrip extends StatelessWidget {
  const _StageStrip({
    required this.icon,
    required this.colour,
    required this.tint,
    required this.text,
    required this.action,
    required this.actionIcon,
    required this.onAction,
  });

  final IconData icon;
  final Color colour;
  final Color tint;
  final String text;
  final String action;
  final IconData actionIcon;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: colour),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AppColors.readable(colour),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colour,
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: onAction,
              icon: Icon(actionIcon, size: 20),
              label: Text(action),
            ),
          ],
        ),
      );
}

/// Where a stage is: all its papers marked, the one going on, ahead, or
/// closed by «قفل المرحلة».
enum StageStatus { done, now, later, closed }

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
    this.number,
    this.status = StageStatus.later,
    this.counted = 0,
    required this.papers,
    required this.open,
    required this.onToggle,
    required this.menu,
    required this.children,
    this.footer,
  });

  /// Shown open or closed, under the name: what to do with the stage now.
  final Widget? footer;

  final CompetitionStage stage;

  /// Its place in the مسابقة, shown in a circle; none when null.
  final int? number;
  final StageStatus status;

  /// How many of [papers] have marks.
  final int counted;
  final List<Competition> papers;
  final bool open;
  final VoidCallback onToggle;
  final Widget? menu;
  final List<Widget> children;

  String get _summary => [
        if (number != null && counted > 0 && counted < papers.length)
          '${AppStrings.papersCountLabel(papers.length)} '
              '(${AppStrings.competitionCountedOf(counted, papers.length)})'
        else
          AppStrings.papersCountLabel(papers.length),
        if (papers.length == 1) dayMonth(papers.single.weekDate),
        if (papers.length > 1)
          AppStrings.competitionsFromTo(
              dayMonth(papers.first.weekDate), dayMonth(papers.last.weekDate)),
      ].join(' • ');

  Widget _badge() {
    final (colour, tint) = switch (status) {
      StageStatus.done => (AppColors.success, AppColors.successTint),
      StageStatus.now => (Colors.white, AppColors.navy),
      StageStatus.later => (AppColors.muted, AppColors.surface),
      StageStatus.closed => (AppColors.success, AppColors.successTint),
    };
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
      child: status == StageStatus.done || status == StageStatus.closed
          ? Icon(
              status == StageStatus.closed
                  ? Icons.lock_rounded
                  : Icons.check_rounded,
              color: colour,
              size: status == StageStatus.closed ? 18 : 22)
          : Text(
              '$number',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: colour,
              ),
            ),
    );
  }

  Widget _chip() {
    final (label, colour, tint) = switch (status) {
      StageStatus.done => (
          AppStrings.competitionStageDone,
          AppColors.success,
          AppColors.successTint
        ),
      StageStatus.now => (
          AppStrings.competitionStageNow,
          AppColors.navy,
          AppColors.navyTint
        ),
      StageStatus.later => (
          AppStrings.competitionStageLater,
          AppColors.muted,
          AppColors.surface
        ),
      StageStatus.closed => (
          AppStrings.competitionStageClosed,
          AppColors.success,
          AppColors.successTint
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: colour,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = status == StageStatus.now;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: now
            ? const BorderSide(color: AppColors.navy, width: 1.5)
            : BorderSide.none,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 4, 12),
              child: Row(
                children: [
                  if (number != null) ...[
                    _badge(),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              stage.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            if (number != null) _chip(),
                          ],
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
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: footer,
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
    this.next = false,
  });

  final Competition paper;

  /// The next one to mark: its day stands out.
  final bool next;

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
              color: count != null
                  ? AppColors.olive
                  : next
                      ? AppColors.coral
                      : AppColors.navy,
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
                      style: next && count == null
                          ? const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.coralText,
                            )
                          : const TextStyle(
                              fontSize: 13, color: AppColors.muted),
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
