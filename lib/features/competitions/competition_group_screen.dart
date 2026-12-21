import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../state/session_controller.dart';
import 'class_summary_tab.dart';
import 'competition_actions.dart';
import 'competition_create_screen.dart';
import 'competition_export_sheet.dart';
import 'competition_levels_sheet.dart';
import 'gifts_tab.dart';
import 'missing_children_screen.dart';
import 'papers_tab.dart';
import 'ranking_tab.dart';

/// One مسابقة: its papers, its ranking, its classes' summary and who received
/// each stage's gift.
class CompetitionGroupScreen extends StatefulWidget {
  const CompetitionGroupScreen({
    super.key,
    required this.year,
    required this.group,
  });

  final AttendanceYear year;
  final CompetitionGroup group;

  @override
  State<CompetitionGroupScreen> createState() => _CompetitionGroupScreenState();
}

class _CompetitionGroupScreenState extends State<CompetitionGroupScreen>
    with SingleTickerProviderStateMixin {
  static const _repository = CompetitionRepository();

  late final TabController _tabs = TabController(length: 4, vsync: this);

  /// As last read; null once someone has deleted it.
  late CompetitionGroup? _group = widget.group;
  CompetitionBoard? _board;
  bool _exporting = false;

  /// The stage «الترتيب» and «ملخص الفصول» show; null is all of them.
  String? _stageId;

  /// The classes «الترتيب» shows; empty is all of them.
  Set<String> _classIds = {};

  /// The level «الترتيب» shows; null is all of them.
  CompetitionLevel? _level;

  /// The stage «سجّل الهدايا» last asked «الهدايا» for.
  String? _giftStage;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// Null when it is gone.
  Future<CompetitionBoard?> _load() async {
    final year = await _repository.year(
      widget.year,
      classIds: context.read<SessionController>().competitionClassIds,
    );
    final group = year.group(widget.group.id);
    final board = group == null ? null : year.boardOf(group.id);
    if (mounted) {
      setState(() {
        _group = group;
        _board = board;
      });
    }
    return board;
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      await exportGrades(context, _board!, _group!, widget.year);
    } catch (e) {
      if (mounted) Ui.error(context, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _delete(bool isAdmin) async {
    final gone = await deleteGroup(context, widget.year.id, _group!,
        isAdmin: isAdmin);
    if (gone && mounted) Navigator.of(context).pop();
  }

  List<CompetitionMenuItem> _menu(bool isAdmin) => [
        (
          Icons.military_tech_outlined,
          AppStrings.levelsTitle,
          () => editCompetitionLevels(context, widget.year.id, _group!.id),
        ),
        (
          Icons.edit_outlined,
          AppStrings.rename,
          () => renameGroup(context, widget.year.id, _group!),
        ),
        if (isAdmin || _board!.countedIn(null).isEmpty)
          (
            Icons.delete_outline,
            AppStrings.deleteCompetition,
            () => _delete(isAdmin),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    // أمين الخدمة, خادم عام and a خادم given «المسابقة». Nothing is added to
    // a past year.
    final canEdit = widget.year.isCurrent && session.canManageCompetitions;
    final ready = _board != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(_group?.name ?? widget.group.name),
        actions: [
          if (ready)
            IconButton(
              tooltip: AppStrings.competitionExportTitle,
              onPressed: _exporting ? null : _export,
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.ios_share_rounded),
            ),
          if (ready && canEdit)
            CompetitionMenu(items: () => _menu(session.isAdmin)),
        ],
        bottom: pillTabs(
          controller: _tabs,
          onDark: true,
          // All four in sight on a small phone: a long name gets smaller.
          tabs: [
            for (final name in const [
              AppStrings.competitionPapers,
              AppStrings.competitionsRanking,
              AppStrings.competitionsSummary,
              AppStrings.competitionGifts,
            ])
              Tab(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(name)),
                ),
              ),
          ],
        ),
      ),
      body: SafeArea(
        child: AsyncSection<CompetitionBoard?>(
          load: _load,
          // Each tab pulls to refresh by itself.
          enableRefresh: false,
          builder: (context, board, reload) => board == null
              ? const Center(
                  child: EmptyState(
                    icon: Icons.emoji_events_outlined,
                    title: AppStrings.competitionGone,
                  ),
                )
              : _pages(board, reload, canEdit),
        ),
      ),
    );
  }

  Widget _pages(
      CompetitionBoard board, Future<void> Function() reload, bool canEdit) {
    // Unless deleted since it was chosen.
    final stageId = board.stages.any((s) => s.id == _stageId) ? _stageId : null;
    void onStage(String? id) => setState(() => _stageId = id);
    return TabBarView(
      controller: _tabs,
      children: [
        PapersTab(
          board: board,
          canEdit: canEdit,
          onRefresh: reload,
          onPaper: (paper, classIds) => openPaper(
            context,
            classIds: classIds,
            year: widget.year,
            paper: paper,
            board: board,
            canEdit: canEdit,
          ),
          onGifts: (stage) {
            setState(() => _giftStage = stage.id);
            _tabs.animateTo(3);
          },
          onNewStage: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  CompetitionCreateScreen(year: widget.year, group: _group),
            ),
          ),
        ),
        RankingTab(
          board: board,
          year: widget.year,
          stageId: stageId,
          classIds:
              _classIds.intersection({for (final c in board.children) c.classId}),
          level: _level,
          onStage: onStage,
          onClasses: (ids) => setState(() => _classIds = ids),
          onLevel: (level) => setState(() => _level = level),
          onRefresh: reload,
        ),
        ClassSummaryTab(
          board: board,
          stageId: stageId,
          onStage: onStage,
          onClass: (id) {
            setState(() {
              _classIds = {id};
              _level = null;
            });
            _tabs.animateTo(1);
          },
          onPaper: (paper) => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => MissingChildrenScreen(
                year: widget.year,
                paper: paper,
                board: board,
                canEdit: canEdit,
              ),
            ),
          ),
          onRefresh: reload,
        ),
        GiftsTab(
          board: board,
          canClose: canEdit,
          stageId: _giftStage,
          onRefresh: reload,
        ),
      ],
    );
  }
}
