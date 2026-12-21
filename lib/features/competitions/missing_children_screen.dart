import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/attendance.dart';
import '../../data/models/child.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../state/session_controller.dart';
import 'class_summary_tab.dart';
import 'competition_detail_screen.dart';

/// Who has no mark in one paper, and how many of the competition's papers
/// each of them handed in.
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

  Widget _page(CompetitionBoard board) {
    final paper = widget.paper;
    final held = board.countedIn(null).length;
    final classes = {for (final c in board.children) c.classId: c.className};
    final missing = board.missing(paper.id, classIds: _classIds);
    final byClass = <String, List<BoardChild>>{};
    for (final c in missing) {
      (byClass[c.classId] ??= []).add(c);
    }
    final handedIn = board.handedIn(paper.id);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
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
                      Text(
                        AppStrings.competitionHandedIn(
                            handedIn, board.children.length),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 8),
                      HandedInBar(
                          handedIn: handedIn, children: board.children.length),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.canEdit) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _openMarks,
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text(AppStrings.competitionEnterMarks),
          ),
        ],
        if (classes.length > 1) ...[
          const SizedBox(height: 10),
          ClassFilterChips(
            classes: [
              for (final c in classes.entries)
                ClassFilterOption(id: c.key, name: c.value),
            ],
            selectedIds: _classIds,
            onChanged: (ids) => setState(() => _classIds = ids),
          ),
        ],
        const SizedBox(height: 10),
        if (missing.isEmpty)
          const EmptyState(
            icon: Icons.task_alt_rounded,
            title: AppStrings.competitionAllHandedIn,
          )
        else
          SectionCard(
            title: AppStrings.competitionMissing,
            icon: Icons.hourglass_bottom_rounded,
            accent: AppColors.coral,
            trailing: _badge(missing.length),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final group in byClass.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 2),
                    child: Text(
                      '${group.first.className} (${group.length})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  for (final c in group)
                    _child(c, board.scoreOf(c.id).papers, held),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _badge(int count) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.coral.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '$count',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.readable(AppColors.coral),
          ),
        ),
      );

  Widget _child(BoardChild child, int handedIn, int held) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.navyTint,
              child: Text(
                child.name.characters.firstOrNull ?? '',
                style: const TextStyle(
                    color: AppColors.navy, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.name,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    AppStrings.competitionChildHandedIn(
                      handedIn,
                      held,
                      girl: child.gender == Gender.girl,
                    ),
                    style:
                        const TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
