import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/class_group_header.dart';
import '../../core/widgets/count_filter_option.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/attendance.dart';
import '../../data/models/child.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../state/session_controller.dart';
import '../children/child_profile_screen.dart';
import 'class_summary_tab.dart';
import 'competition_detail_screen.dart';

/// Which children to list by what they handed in.
enum _Show { all, none, some }

/// One paper to read: each child's mark in it, or that they have none. The
/// other side of the switch is the whole competition: how many of its papers
/// each handed in, and the last one.
class MissingChildrenScreen extends StatefulWidget {
  const MissingChildrenScreen({
    super.key,
    required this.year,
    required this.paper,
    required this.board,
    required this.canEdit,
  });

  final AttendanceYear year;
  final Competition paper;

  /// As the page before this one read it; read again after a change.
  final CompetitionBoard board;
  final bool canEdit;

  @override
  State<MissingChildrenScreen> createState() => _MissingChildrenScreenState();
}

class _MissingChildrenScreenState extends State<MissingChildrenScreen> {
  late CompetitionBoard? _given = widget.board;

  /// The classes chosen; empty is all of them.
  Set<String> _classIds = {};

  _Show _show = _Show.all;

  /// The whole competition, not this paper alone.
  bool _whole = false;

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
          builder: (_) => CompetitionDetailScreen(competition: widget.paper),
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

  void _openChild(BoardChild child) => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ChildProfileScreen(childId: child.id),
        ),
      );

  Widget _page(CompetitionBoard board) {
    final paper = widget.paper;
    final held = board.countedIn(null).length;
    final marked = board.hasMarks(paper.id);
    // An old paper is in no competition.
    final canSwitch = paper.stageId != null && held > 0;
    final whole = canSwitch && _whole;
    final classes = {for (final c in board.children) c.classId: c.className};
    // One left after the class went is not a filter any more.
    final classIds = _classIds.intersection(classes.keys.toSet());
    final missing = board.missing(paper.id, classIds: classIds);
    final inClasses = [
      for (final c in board.children)
        if (classIds.isEmpty || classIds.contains(c.classId)) c,
    ];
    final handedIn = [
      for (final c in inClasses)
        if (board.markOf(c.id, paper.id) != null) c,
    ];
    final (none, some) = whole
        ? (
            [
              for (final c in inClasses)
                if (board.scoreOf(c.id).papers == 0) c,
            ],
            [
              for (final c in inClasses)
                if (board.scoreOf(c.id).papers > 0) c,
            ],
          )
        : (missing, handedIn);
    final listed = whole || marked;
    final shown = [
      if (_show != _Show.some) ...none,
      if (_show != _Show.none) ...some,
    ];
    final groups = groupByClass(shown, (c) => c.classId, classes.keys.toList());
    final items = <Object>[
      for (final (classId, children) in groups) ...[
        if (classes.length > 1) (classId, children.length),
        ...children,
      ],
    ];
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        if (canSwitch) ...[
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                label: Text(AppStrings.competitionThisPaper),
              ),
              ButtonSegment(
                value: true,
                label: Text(AppStrings.competitionWhole),
              ),
            ],
            selected: {whole},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _whole = s.first),
          ),
        ],
        if (!listed)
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
          Row(
            children: [
              Expanded(
                flex: 4,
                child: CountFilterOption(
                  label: AppStrings.all,
                  count: none.length + some.length,
                  selected: _show == _Show.all,
                  color: AppColors.navy,
                  tint: AppColors.navyTint,
                  onTap: () => setState(() => _show = _Show.all),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 6,
                child: CountFilterOption(
                  label: AppStrings.competitionMissing,
                  count: none.length,
                  selected: _show == _Show.none,
                  color: AppColors.coralText,
                  tint: AppColors.coralTint,
                  onTap: () => setState(() => _show = _Show.none),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: CountFilterOption(
                  label: AppStrings.competitionHandedInTab,
                  count: some.length,
                  selected: _show == _Show.some,
                  color: AppColors.success,
                  tint: AppColors.successTint,
                  onTap: () => setState(() => _show = _Show.some),
                ),
              ),
            ],
          ),
          if (classes.length > 1) ...[
            const SizedBox(height: 10),
            ClassFilterChips(
              classes: [
                for (final c in classes.entries)
                  ClassFilterOption(id: c.key, name: c.value),
              ],
              selectedIds: classIds,
              onChanged: (ids) => setState(() => _classIds = ids),
            ),
          ],
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: EmptyState(
                icon: _show == _Show.some
                    ? Icons.hourglass_bottom_rounded
                    : Icons.task_alt_rounded,
                title: switch ((_show == _Show.some, whole)) {
                  (true, true) => AppStrings.competitionNobodyHandedIn,
                  (true, false) => AppStrings.competitionNobodyHandedPaper,
                  (false, true) => AppStrings.competitionAllHandedSome,
                  (false, false) => AppStrings.competitionAllHandedIn,
                },
              ),
            ),
        ],
      ],
    );
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: listed ? items.length + 1 : 1,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) => i == 0
          ? header
          : switch (items[i - 1]) {
              (final String classId, final int count) => ClassGroupHeader(
                  name: classes[classId] ?? '',
                  count: count,
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                ),
              final BoardChild child when whole => _WholeRow(
                  child: child,
                  papers: board.scoreOf(child.id).papers,
                  held: held,
                  last: board.lastHandedIn(child.id),
                  onTap: () => _openChild(child),
                ),
              final BoardChild child => _PaperRow(
                  child: child,
                  mark: board.markOf(child.id, paper.id),
                  maxMark: paper.maxMark,
                  onTap: () => _openChild(child),
                ),
              _ => const SizedBox.shrink(),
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

/// A child in this paper: their mark, or «لسه».
class _PaperRow extends StatelessWidget {
  const _PaperRow({
    required this.child,
    required this.mark,
    required this.maxMark,
    required this.onTap,
  });

  final BoardChild child;
  final int? mark;
  final int maxMark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => switch (mark) {
        final mark? => _ChildCard(
            name: child.name,
            colour: AppColors.success,
            status: AppStrings.marksOf(mark, maxMark),
            onTap: onTap,
          ),
        null => _ChildCard(
            name: child.name,
            colour: AppColors.coral,
            status: AppStrings.giftFilterNotYet,
            onTap: onTap,
          ),
      };
}

/// A child in the whole competition: how many papers they handed in of those
/// held, and the last one with its day.
class _WholeRow extends StatelessWidget {
  const _WholeRow({
    required this.child,
    required this.papers,
    required this.held,
    required this.last,
    required this.onTap,
  });

  final BoardChild child;
  final int papers;
  final int held;

  /// Null for none.
  final Competition? last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final last = this.last;
    if (last == null) {
      return _ChildCard(
        name: child.name,
        colour: AppColors.coral,
        status: AppStrings.giftFilterNotYet,
        onTap: onTap,
        details: [
          Text(
            AppStrings.competitionHandedNone(girl: child.gender == Gender.girl),
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ],
      );
    }
    final colour = papers == held ? AppColors.success : AppColors.gold;
    return _ChildCard(
      name: child.name,
      colour: colour,
      status: AppStrings.competitionOf(papers, held),
      onTap: onTap,
      details: [
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: papers / held,
            minHeight: 6,
            color: colour,
            backgroundColor: colour.withValues(alpha: 0.14),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.history_rounded, size: 16, color: AppColors.muted),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                AppStrings.competitionLastHandedIn(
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

/// A child's name beside how they stand, in its [colour]. Opens their page, to
/// call or follow up.
class _ChildCard extends StatelessWidget {
  const _ChildCard({
    required this.name,
    required this.colour,
    required this.status,
    required this.onTap,
    this.details = const [],
  });

  final String name;
  final Color colour;
  final String status;
  final VoidCallback onTap;
  final List<Widget> details;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(color: colour, width: 5),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: colour.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                status,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.readable(colour),
                                ),
                              ),
                            ),
                          ],
                        ),
                        ...details,
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppColors.muted),
                ],
              ),
            ),
          ),
        ),
      );
}
