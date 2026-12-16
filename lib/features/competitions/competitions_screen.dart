import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../data/services/excel_service.dart';
import '../../data/services/file_service.dart';
import '../../state/session_controller.dart';
import 'class_summary_tab.dart';
import 'competition_export_sheet.dart';
import 'competition_import_screen.dart';
import 'missing_children_screen.dart';
import 'papers_tab.dart';
import 'ranking_tab.dart';

/// What the page shows: one year, read once.
class _YearData {
  const _YearData({
    required this.years,
    required this.year,
    required this.board,
    required this.blocked,
  });

  /// The years to choose from.
  final List<AttendanceYear> years;
  final AttendanceYear year;
  final CompetitionBoard board;
  final Set<DateTime> blocked;
}

class CompetitionsScreen extends StatefulWidget {
  const CompetitionsScreen({super.key});

  @override
  State<CompetitionsScreen> createState() => _CompetitionsScreenState();
}

class _CompetitionsScreenState extends State<CompetitionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  static const _repository = CompetitionRepository();
  bool _exporting = false;

  final _sectionKey = GlobalKey<AsyncSectionState<_YearData?>>();

  /// The chosen year; null is the current one.
  String? _yearId;

  /// Nothing is added to a past year.
  bool _pastYear = false;

  /// The stage «الترتيب» and «ملخص الفصول» show; null is the whole year.
  String? _stageId;

  /// The classes «الترتيب» shows; empty is all of them.
  Set<String> _classIds = {};

  AttendanceYear? _shownOf(List<AttendanceYear> years) => years.isEmpty
      ? null
      : years.firstWhere(
          (y) => _yearId == null ? y.isCurrent : y.id == _yearId,
          orElse: () => years.first,
        );

  /// Null when there is no year at all.
  Future<_YearData?> _load() async {
    final years = await _repository.yearsWithPapers();
    final year = _shownOf(years);
    if (year == null) return null;
    final board = _repository.board(year);
    final blocked = _repository.blockedSaturdays(year.id);
    // Together: one after the other is a long wait on a phone.
    await Future.wait([board, blocked]);
    return _YearData(
      years: years,
      year: year,
      board: await board,
      blocked: await blocked,
    );
  }

  /// The chosen stage, unless it has been deleted since.
  String? _stageIn(CompetitionBoard board) =>
      board.stages.any((s) => s.id == _stageId) ? _stageId : null;

  /// The chosen classes that still have children.
  Set<String> _classesIn(CompetitionBoard board) =>
      _classIds.intersection({for (final c in board.children) c.classId});

  void _chooseYear(AttendanceYear year) {
    setState(() {
      // Its stages are its own, and a past one's classes too.
      if (_yearId != year.id) {
        _stageId = null;
        _classIds = {};
      }
      _yearId = year.id;
      _pastYear = !year.isCurrent;
    });
    _sectionKey.currentState?.reload();
  }

  /// Opens the import, then the tab it was left for.
  Future<void> _import() async {
    try {
      final year = (await _repository.yearsWithPapers())
          .where((y) => y.isCurrent)
          .firstOrNull;
      if (!mounted) return;
      if (year == null) {
        Ui.info(context, AppStrings.competitionsNoYear);
        return;
      }
      final tab = await Navigator.of(context).push<int>(MaterialPageRoute(
          builder: (_) => CompetitionImportScreen(year: year)));
      if (tab == null || !mounted) return;
      _chooseYear(year);
      _tabs.animateTo(tab);
    } catch (e) {
      if (mounted) Ui.error(context, e);
    }
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final years = await _repository.yearsWithPapers();
      final year = _shownOf(years);
      final board = year == null ? null : await _repository.board(year);
      if (!mounted) return;
      final choice = board == null
          ? const GradesExport.papers()
          : await chooseGradesExport(context, board);
      if (choice == null || !mounted) return;
      if (choice.papers) {
        await _exportPapers();
        return;
      }
      final stage =
          board!.stages.where((s) => s.id == choice.stageId).firstOrNull;
      await _share(
        [
          AppStrings.competitionsMarks,
          if (stage != null) stage.name,
          year!.name,
        ].join(' - '),
        ExcelService.competitionGradesWorkbook(board, stageId: choice.stageId),
      );
    } catch (e) {
      if (mounted) Ui.error(context, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _share(String name, List<int> bytes) async {
    await FileService.saveAndShare(
      fileName: FileService.xlsxName(name),
      bytes: bytes,
      shareText: name,
    );
    if (mounted) Ui.success(context, AppStrings.exportDone);
  }

  /// A sheet for each of the papers picked.
  Future<void> _exportPapers() async {
    final all = await _repository.listCompetitions();
    if (!mounted) return;
    if (all.isEmpty) {
      Ui.info(context, AppStrings.noCompetitions);
      return;
    }
    final picked = await showModalBottomSheet<List<Competition>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExportPickerSheet(competitions: all),
    );
    if (picked == null || picked.isEmpty || !mounted) return;

    final session = context.read<SessionController>();
    final names = {
      for (final c in session.visibleClasses) c.classId: c.className,
    };
    final children = await const ChildRepository().all(includeInactive: true);
    final marks = await _repository.marksFor([for (final c in picked) c.id]);
    final bytes = ExcelService.competitionsWorkbook(
      competitions: picked,
      children: children,
      marks: marks,
      classNameOf: (id) => names[id] ?? AppStrings.unknown,
    );
    await _share(AppStrings.exportCompetitions, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.competitions),
        actions: [
          IconButton(
            tooltip: AppStrings.exportCompetitions,
            onPressed: _exporting ? null : _export,
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share_rounded),
          ),
          if (session.isAdmin && !_pastYear)
            PopupMenuButton<VoidCallback>(
              icon: const Icon(Icons.more_vert),
              onSelected: (run) => run(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _import,
                  child: const Text(AppStrings.competitionImport),
                ),
              ],
            ),
        ],
        bottom: pillTabs(
          controller: _tabs,
          onDark: true,
          tabs: const [
            Tab(text: AppStrings.competitions),
            Tab(text: AppStrings.competitionsRanking),
            Tab(text: AppStrings.competitionsSummary),
          ],
        ),
      ),
      body: SafeArea(
        child: AsyncSection<_YearData?>(
          key: _sectionKey,
          load: _load,
          // Each tab pulls to refresh by itself.
          enableRefresh: false,
          builder: (context, data, reload) => Column(
            children: [
              if (data != null && data.years.length > 1)
                _YearChips(
                  years: data.years,
                  chosen: data.year,
                  onChoose: _chooseYear,
                ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    if (data == null)
                      for (var i = 0; i < 3; i++)
                        const Center(
                          child: EmptyState(
                            icon: Icons.emoji_events_outlined,
                            title: AppStrings.competitionsNoYear,
                          ),
                        )
                    else ...[
                      PapersTab(
                        // Another year starts with its own stages open.
                        key: ValueKey(data.year.id),
                        year: data.year,
                        board: data.board,
                        blocked: data.blocked,
                        // أمين الخدمة, خادم عام and a خادم given «المسابقة».
                        canEdit: data.year.isCurrent &&
                            session.canManageCompetitions,
                        isAdmin: session.isAdmin,
                        onRefresh: reload,
                        onImport: _import,
                      ),
                      RankingTab(
                        board: data.board,
                        year: data.year,
                        stageId: _stageIn(data.board),
                        classIds: _classesIn(data.board),
                        onStage: (id) => setState(() => _stageId = id),
                        onClasses: (ids) => setState(() => _classIds = ids),
                        onRefresh: reload,
                      ),
                      ClassSummaryTab(
                        board: data.board,
                        stageId: _stageIn(data.board),
                        onStage: (id) => setState(() => _stageId = id),
                        onClass: (id) {
                          setState(() => _classIds = {id});
                          _tabs.animateTo(1);
                        },
                        onPaper: (paper) => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => MissingChildrenScreen(
                              year: data.year,
                              paper: paper,
                              board: data.board,
                              canEdit: data.year.isCurrent &&
                                  session.canManageCompetitions,
                            ),
                          ),
                        ),
                        onRefresh: reload,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _YearChips extends StatelessWidget {
  const _YearChips({
    required this.years,
    required this.chosen,
    required this.onChoose,
  });

  final List<AttendanceYear> years;
  final AttendanceYear chosen;
  final ValueChanged<AttendanceYear> onChoose;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              for (final y in years)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(y.name),
                    selected: y.id == chosen.id,
                    selectedColor: AppColors.navy.withValues(alpha: 0.15),
                    onSelected: (_) => onChoose(y),
                  ),
                ),
            ],
          ),
        ),
      );
}

class _ExportPickerSheet extends StatefulWidget {
  const _ExportPickerSheet({required this.competitions});

  final List<Competition> competitions;

  @override
  State<_ExportPickerSheet> createState() => _ExportPickerSheetState();
}

class _ExportPickerSheetState extends State<_ExportPickerSheet> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final all = widget.competitions;
    final allSelected = _selected.length == all.length;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.exportCompetitionsHint,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      if (allSelected) {
                        _selected.clear();
                      } else {
                        _selected.addAll(all.map((c) => c.id));
                      }
                    }),
                    child: Text(allSelected
                        ? AppStrings.clearSelection
                        : AppStrings.selectAll),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: all.length,
                itemBuilder: (context, i) {
                  final c = all[i];
                  return CheckboxListTile(
                    value: _selected.contains(c.id),
                    onChanged: (v) => setState(() {
                      v == true ? _selected.add(c.id) : _selected.remove(c.id);
                    }),
                    title: Text(c.title),
                    subtitle: Text(
                        '${AppDateUtils.formatDate(c.weekDate)}  •  / ${c.maxMark}'),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.of(context).pop(
                            all.where((c) => _selected.contains(c.id)).toList(),
                          ),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: Text(
                      '${AppStrings.exportSelected} (${_selected.length})'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
