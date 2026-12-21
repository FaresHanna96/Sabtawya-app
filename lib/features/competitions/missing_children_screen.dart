import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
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

/// Which children to list by whether they handed the paper in.
enum _Show { all, missing, handedIn }

/// One paper to read: who has not handed it in yet, and who has with their
/// mark; for each, how many of the competition's papers they handed in.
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
    final marked = board.hasMarks(paper.id);
    // Whoever is left comes first.
    final shown = [
      if (_show != _Show.handedIn) ...missing,
      if (_show != _Show.missing) ...handedIn,
    ];
    final groups =
        groupByClass(shown, (c) => c.classId, classes.keys.toList());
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
          Row(
            children: [
              Expanded(
                flex: 4,
                child: CountFilterOption(
                  label: AppStrings.all,
                  count: missing.length + handedIn.length,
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
                  count: missing.length,
                  selected: _show == _Show.missing,
                  color: AppColors.coralText,
                  tint: AppColors.coralTint,
                  onTap: () => setState(() => _show = _Show.missing),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: CountFilterOption(
                  label: AppStrings.competitionHandedInTab,
                  count: handedIn.length,
                  selected: _show == _Show.handedIn,
                  color: AppColors.success,
                  tint: AppColors.successTint,
                  onTap: () => setState(() => _show = _Show.handedIn),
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
                icon: _show == _Show.handedIn
                    ? Icons.hourglass_bottom_rounded
                    : Icons.task_alt_rounded,
                title: _show == _Show.handedIn
                    ? AppStrings.competitionNobodyHandedIn
                    : AppStrings.competitionAllHandedIn,
              ),
            ),
        ],
      ],
    );
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: marked ? items.length + 1 : 1,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) => i == 0
          ? header
          : switch (items[i - 1]) {
              (final String classId, final int count) => ClassGroupHeader(
                  name: classes[classId] ?? '',
                  count: count,
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                ),
              final BoardChild child => _ChildRow(
                  child: child,
                  mark: board.markOf(child.id, paper.id),
                  maxMark: paper.maxMark,
                  papers: board.scoreOf(child.id).papers,
                  held: held,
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
                            : AppStrings.competitionHandedIn(n, of),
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

/// One child: their mark in this paper, or none, and how many papers they have
/// handed in so far. Opens their page, to call or follow up.
class _ChildRow extends StatelessWidget {
  const _ChildRow({
    required this.child,
    required this.mark,
    required this.maxMark,
    required this.papers,
    required this.held,
    required this.onTap,
  });

  final BoardChild child;
  final int? mark;
  final int maxMark;
  final int papers;
  final int held;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colour = mark == null ? AppColors.coral : AppColors.success;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 40,
                decoration: BoxDecoration(
                  color: colour,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 10),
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
                    Text(
                      AppStrings.competitionChildHandedIn(
                        papers,
                        held,
                        girl: child.gender == Gender.girl,
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: papers == 0 ? FontWeight.w700 : null,
                        color: papers == 0
                            ? AppColors.coralText
                            : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: mark == null
                      ? AppColors.coralTint
                      : AppColors.successTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  switch (mark) {
                    null => AppStrings.giftFilterNotYet,
                    final m => AppStrings.marksOf(m, maxMark),
                  },
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: mark == null
                        ? AppColors.coralText
                        : AppColors.success,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
