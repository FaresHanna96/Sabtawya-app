import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/online_action.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/models/competition_setup.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../data/services/competition_dates.dart';
import '../../data/services/competition_planner.dart';
import 'competition_detail_screen.dart';
import 'competition_form_screen.dart';
import 'competition_levels_sheet.dart';
import 'missing_children_screen.dart';

/// The year's papers by stage, and everything that sets them up: adding,
/// changing, ordering, moving a week, and the levels.
///
/// A change is refused when the server no longer has what the page shows, and
/// the page reloads by itself after every one.
class PapersTab extends StatefulWidget {
  const PapersTab({
    super.key,
    required this.year,
    required this.board,
    required this.blocked,
    required this.canEdit,
    required this.isAdmin,
    required this.onRefresh,
    required this.onImport,
  });

  final AttendanceYear year;
  final CompetitionBoard board;

  /// See [CompetitionDates.blocked].
  final Set<DateTime> blocked;

  /// False for a past year.
  final bool canEdit;
  final bool isAdmin;
  final Future<void> Function() onRefresh;

  /// Opens «استيراد من شيت الدرجات». The admin only.
  final VoidCallback onImport;

  @override
  State<PapersTab> createState() => _PapersTabState();
}

class _PapersTabState extends State<PapersTab> {
  static const _repository = CompetitionRepository();

  /// Stages opened or closed by hand.
  final _open = <String, bool>{};

  CompetitionBoard get _board => widget.board;

  /// The papers as the date rules see them, to know what can be done before
  /// asking the server.
  late CompetitionPlanner _planner = _plannerOf();

  @override
  void didUpdateWidget(PapersTab old) {
    super.didUpdateWidget(old);
    _planner = _plannerOf();
  }

  CompetitionPlanner _plannerOf() => CompetitionPlanner(
        CompetitionSetup(
          version: '',
          levels: _board.levels,
          stages: [
            for (final s in _board.stages)
              SetupStage(id: s.id, name: s.name, papers: [
                for (final p in _board.papersOf(s.id))
                  SetupPaper(
                    id: p.id,
                    title: p.title,
                    maxMark: p.maxMark,
                    date: AppDateUtils.dateOnly(p.weekDate),
                    marks: _board.hasMarks(p.id) ? 1 : 0,
                  ),
              ]),
          ],
        ),
        widget.blocked,
      );

  // ------------------------------------------------------------------ changes

  Future<void> _openForm({Competition? paper, String? stageId}) async {
    if (!Ui.requireOnline(context)) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CompetitionFormScreen(
          year: widget.year,
          competition: paper,
          stageId: stageId,
        ),
      ),
    );
  }

  Future<void> _openMarks(Competition paper) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          // Nothing is added to a past year: only who handed in.
          builder: (_) => widget.canEdit
              ? CompetitionDetailScreen(competition: paper)
              : MissingChildrenScreen(
                  year: widget.year,
                  paper: paper,
                  board: _board,
                  canEdit: false,
                ),
        ),
      );

  Future<void> _change(
    CompetitionSetup? Function(CompetitionPlanner planner) change,
  ) {
    final seen = _planner.setup;
    return runOnline(
      context,
      () async {
        final now = await _repository.planner(widget.year.id);
        // What was confirmed is what this page shows, nothing newer.
        if (!now.setup.sameAs(seen)) {
          unawaited(widget.onRefresh());
          throw AppFailure(AppStrings.competitionsChanged);
        }
        final next = change(now);
        if (next == null) throw AppFailure(AppStrings.competitionNoRoom);
        await _repository.saveSetup(widget.year.id, next);
      },
      offlineMessage: AppStrings.needsConnection,
    );
  }

  Future<void> _deletePaper(Competition paper) async {
    final marked = _board.hasMarks(paper.id);
    final yes = await Ui.confirm(
      context,
      title: AppStrings.deleteCompetition,
      message: marked
          ? AppStrings.confirmDeleteCompetition
          : AppStrings.competitionDeleteBlank(paper.title),
      confirmLabel: AppStrings.delete,
      destructive: true,
    );
    if (!yes || !mounted) return;
    // Papers with marks or outside the stages go by the admin's delete.
    if (marked || paper.stageId == null) {
      await runOnline(
        context,
        () => _repository.deleteCompetition(paper.id),
        offlineMessage: AppStrings.needsConnection,
      );
    } else {
      await _change((planner) => planner.removePaper(paper.id));
    }
  }

  Future<void> _renameStage(CompetitionStage stage) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(name: stage.name),
    );
    if (name == null || name == stage.name || !mounted) return;
    await _change((planner) => planner.renameStage(stage.id, name));
  }

  Future<void> _deleteStage(CompetitionStage stage) async {
    final yes = await Ui.confirm(
      context,
      title: AppStrings.deleteStage,
      message: AppStrings.competitionDeleteStage(
          stage.name, _board.papersOf(stage.id).length),
      confirmLabel: AppStrings.delete,
      destructive: true,
    );
    if (yes && mounted) {
      await _change((planner) => planner.removeStage(stage.id));
    }
  }

  /// The dates when [paper] and every later one move a week; null when they
  /// can't.
  Map<String, DateTime>? _shifted(Competition paper, {required bool later}) {
    final dates = CompetitionDates(widget.blocked);
    final papers = [
      for (final p in _planner.setup.papers)
        DatedPaper(key: p.id!, date: p.date, hasMarks: p.hasMarks),
    ];
    return later
        ? dates.postpone(papers, paper.id)
        : dates.advance(papers, paper.id);
  }

  Future<void> _shift(Competition paper, {required bool later}) async {
    final dates = _shifted(paper, later: later);
    if (dates == null) return;
    final now = {for (final p in _planner.setup.papers) p.id!: p.date!};
    final day = AppDateUtils.formatWeekdayMonth(dates[paper.id]!);
    final others = dates.length > 1;
    final label = later ? AppStrings.postponeWeek : AppStrings.advanceWeek;
    final yes = await Ui.confirm(
      context,
      title: label,
      message: later
          ? AppStrings.competitionPostpone(paper.title, day, others)
          : AppStrings.competitionAdvance(paper.title, day, others),
      confirmLabel: label,
    );
    if (!yes || !mounted) return;
    await runOnline(
      context,
      () => _repository.movePapers(widget.year.id, [
        for (final e in dates.entries)
          (id: e.key, from: now[e.key]!, to: e.value),
      ]),
      offlineMessage: AppStrings.needsConnection,
    );
  }

  // ------------------------------------------------------------------- menus

  static PopupMenuItem<VoidCallback> _item(
    IconData icon,
    String label,
    VoidCallback? action, {
    bool danger = false,
  }) {
    final color = danger ? AppColors.danger : null;
    return PopupMenuItem<VoidCallback>(
      value: action,
      enabled: action != null,
      child: ListTile(
        enabled: action != null,
        leading: Icon(icon, color: color),
        title: Text(label, style: TextStyle(color: color)),
        contentPadding: EdgeInsets.zero,
      ),
    );
  }

  static Widget _menu(List<PopupMenuEntry<VoidCallback>> Function() items) =>
      PopupMenuButton<VoidCallback>(
        icon: const Icon(Icons.more_vert),
        onSelected: (action) => action(),
        itemBuilder: (_) => items(),
      );

  Widget? _paperMenu(Competition paper) {
    if (!widget.canEdit) return null;
    final staged = paper.stageId != null;
    return _menu(() {
      VoidCallback? move(int by) => _planner.movePaper(paper.id, by) == null
          ? null
          : () => _change((planner) => planner.movePaper(paper.id, by));
      return [
        _item(Icons.edit_outlined, AppStrings.edit,
            () => _openForm(paper: paper)),
        if (staged) ...[
          _item(Icons.arrow_upward_rounded, AppStrings.moveEarlier, move(-1)),
          _item(Icons.arrow_downward_rounded, AppStrings.moveLater, move(1)),
        ],
        if (widget.isAdmin || (staged && !_board.hasMarks(paper.id)))
          _item(
            Icons.delete_outline,
            AppStrings.delete,
            () => _deletePaper(paper),
            danger: true,
          ),
      ];
    });
  }

  Widget? _stageMenu(CompetitionStage stage) {
    if (!widget.canEdit) return null;
    return _menu(() {
      VoidCallback? move(int by) => _planner.moveStage(stage.id, by) == null
          ? null
          : () => _change((planner) => planner.moveStage(stage.id, by));
      return [
        _item(Icons.edit_outlined, AppStrings.renameStage,
            () => _renameStage(stage)),
        _item(Icons.arrow_upward_rounded, AppStrings.moveEarlier, move(-1)),
        _item(Icons.arrow_downward_rounded, AppStrings.moveLater, move(1)),
        if (_board.countedIn(stage.id).isEmpty)
          _item(
            Icons.delete_outline,
            AppStrings.delete,
            () => _deleteStage(stage),
            danger: true,
          ),
      ];
    });
  }

  // -------------------------------------------------------------------- page

  Widget _row(Competition paper) => PaperRow(
        key: ValueKey(paper.id),
        paper: paper,
        handedIn: _board.hasMarks(paper.id) ? _board.handedIn(paper.id) : null,
        children: _board.children.length,
        menu: _paperMenu(paper),
        onTap: () => _openMarks(paper),
      );

  @override
  Widget build(BuildContext context) {
    final stages = _board.stages;
    final unstaged = _board.unstaged;
    if (stages.isEmpty && unstaged.isEmpty) return _empty();

    final next = widget.canEdit ? _board.next : null;
    final counted = _board.countedIn(null);
    final openByItself = {
      if (next != null) next.stageId,
      if (counted.isNotEmpty) counted.last.stageId,
    };
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: widget.onRefresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              if (next != null) ...[
                _nextCard(next),
                const SizedBox(height: 10),
              ],
              for (final stage in stages) ...[
                _stageCard(
                    stage, _open[stage.id] ?? openByItself.contains(stage.id)),
                const SizedBox(height: 10),
              ],
              if (unstaged.isNotEmpty) ...[
                SectionCard(
                  key: const ValueKey('unstaged'),
                  title: AppStrings.competitionsUnstaged,
                  accent: AppColors.muted,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        AppStrings.competitionsUnstagedHint,
                        style: TextStyle(fontSize: 13, color: AppColors.muted),
                      ),
                      for (final p in unstaged) _row(p),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              _levelsCard(),
            ],
          ),
        ),
        if (widget.canEdit)
          PositionedDirectional(
            bottom: 24,
            end: 16,
            child: FloatingActionButton.extended(
              onPressed: _openForm,
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.addCompetition),
            ),
          ),
      ],
    );
  }

  Widget _empty() => RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
          children: [
            const SizedBox(height: 60),
            EmptyState(
              icon: Icons.emoji_events_outlined,
              title: AppStrings.competitionsEmptyYear,
              action: widget.canEdit
                  ? Column(
                      children: [
                        FilledButton.icon(
                          onPressed: _openForm,
                          icon: const Icon(Icons.add),
                          label: const Text(AppStrings.addCompetition),
                        ),
                        if (widget.isAdmin) ...[
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: widget.onImport,
                            icon: const Icon(Icons.upload_file_rounded),
                            label: const Text(AppStrings.competitionImport),
                          ),
                        ],
                      ],
                    )
                  : null,
            ),
          ],
        ),
      );

  Widget _nextCard(Competition next) => _NextPaper(
        key: const ValueKey('next-paper'),
        paper: next,
        onBreak: widget.blocked.contains(AppDateUtils.dateOnly(next.weekDate)),
        onPostpone: () => _shift(next, later: true),
        menu: _menu(() => [
              _item(
                Icons.undo_rounded,
                AppStrings.advanceWeek,
                _shifted(next, later: false) == null
                    ? null
                    : () => _shift(next, later: false),
              ),
              _item(Icons.edit_outlined, AppStrings.edit,
                  () => _openForm(paper: next)),
            ]),
      );

  Widget _stageCard(CompetitionStage stage, bool open) {
    final papers = _board.papersOf(stage.id);
    // All held: the newest first. Otherwise in the order they come.
    final held = papers.every((p) => _board.hasMarks(p.id));
    return StageCard(
      key: ValueKey(stage.id),
      stage: stage,
      papers: papers,
      open: open,
      onToggle: () => setState(() => _open[stage.id] = !open),
      menu: _stageMenu(stage),
      children: [
        for (final p in held ? papers.reversed : papers) _row(p),
        if (widget.canEdit)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _openForm(stageId: stage.id),
              icon: const Icon(Icons.add, size: 20),
              label: const Text(AppStrings.competitionInStage),
            ),
          ),
      ],
    );
  }

  Widget _levelsCard() {
    final levels = _board.levels;
    return SectionCard(
      title: AppStrings.levelsTitle,
      accent: AppColors.gold,
      trailing: widget.canEdit
          ? TextButton(
              onPressed: () => editCompetitionLevels(context, widget.year),
              child: const Text(AppStrings.edit),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.competitionLevelsLine(
                levels.firstPct, levels.secondPct, levels.thirdPct),
            style: const TextStyle(fontSize: 15),
          ),
          const SizedBox(height: 4),
          const Text(
            AppStrings.competitionLevelsHint,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

/// «النهارده», «السبت الجاي», «مستنية الدرجات» (its day is gone) or «لسه», for
/// a paper without marks.
String _whenLabel(DateTime date) {
  final today = AppDateUtils.dateOnly(DateTime.now());
  final day = AppDateUtils.dateOnly(date);
  if (day == today) return AppStrings.competitionToday;
  if (day.isBefore(today)) return AppStrings.competitionAwaitingMarks;
  return day == AppDateUtils.nextSaturday(today)
      ? AppStrings.competitionThisSaturday
      : AppStrings.competitionNotYet;
}

class _NextPaper extends StatelessWidget {
  const _NextPaper({
    super.key,
    required this.paper,
    required this.onBreak,
    required this.onPostpone,
    required this.menu,
  });

  final Competition paper;

  /// Its Saturday became a holiday.
  final bool onBreak;
  final VoidCallback onPostpone;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final when = _whenLabel(paper.weekDate);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 4, 12),
        child: Row(
          children: [
            DateCube(date: paper.weekDate, color: AppColors.gold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    when == AppStrings.competitionNotYet
                        ? AppStrings.competitionNext
                        : when,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.readable(AppColors.gold),
                    ),
                  ),
                  Text(
                    paper.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  if (onBreak)
                    const Text(
                      AppStrings.competitionOnBreak,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.danger,
                      ),
                    ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onPostpone,
              icon: const Icon(Icons.event_repeat_rounded, size: 20),
              label: const Text(AppStrings.postponeWeek),
            ),
            menu,
          ],
        ),
      ),
    );
  }
}

/// One stage: its name, dates and full marks, with its papers when open.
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

  static String _day(DateTime d) =>
      '${d.day} ${AppDateUtils.monthName(d.month)}';

  String get _summary {
    if (papers.isEmpty) return AppStrings.noCompetitions;
    final first = _day(papers.first.weekDate);
    return [
      AppStrings.competitionsCountLabel(papers.length),
      papers.length == 1
          ? first
          : AppStrings.competitionsFromTo(first, _day(papers.last.weekDate)),
    ].join(' • ');
  }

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
                  if (papers.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.navy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        AppStrings.competitionOutOf(
                            papers.fold(0, (sum, p) => sum + p.maxMark)),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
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
    required this.menu,
    required this.onTap,
  });

  final Competition paper;

  /// Null while nobody has a mark in it.
  final int? handedIn;

  /// How many children there are in all.
  final int children;
  final Widget? menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = handedIn;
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
                  Text(
                    count == null
                        ? _whenLabel(paper.weekDate)
                        : AppStrings.competitionHandedIn(count, children),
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
            menu ??
                const Padding(
                  padding: EdgeInsets.all(12),
                  child:
                      Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                ),
          ],
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.name});

  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title:
            const Text(AppStrings.renameStage, style: TextStyle(fontSize: 17)),
        content: TextField(
          controller: _name,
          autofocus: true,
          decoration:
              const InputDecoration(labelText: AppStrings.competitionStageName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(AppStrings.cancel),
          ),
          ListenableBuilder(
            listenable: _name,
            builder: (context, _) => FilledButton(
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () => Navigator.of(context).pop(_name.text.trim()),
              child: const Text(AppStrings.save),
            ),
          ),
        ],
      );
}
