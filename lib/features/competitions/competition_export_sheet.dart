import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../data/services/excel_service.dart';
import '../../data/services/file_service.dart';
import '../../state/session_controller.dart';

/// What to export: all of it, one stage, or papers picked one by one.
@immutable
class GradesExport {
  const GradesExport.all()
      : stageId = null,
        papers = false;
  const GradesExport.stage(String this.stageId) : papers = false;
  const GradesExport.papers()
      : stageId = null,
        papers = true;

  final String? stageId;
  final bool papers;

  @override
  bool operator ==(Object other) =>
      other is GradesExport &&
      other.stageId == stageId &&
      other.papers == papers;

  @override
  int get hashCode => Object.hash(stageId, papers);
}

/// Asks what to export of [group], then shares it as an Excel file.
Future<void> exportGrades(BuildContext context, CompetitionBoard board,
    CompetitionGroup group, AttendanceYear year) async {
  final papers = board.papersOf(null);
  if (papers.isEmpty) {
    Ui.info(context, AppStrings.papersCountLabel(0));
    return;
  }
  final choice = await chooseGradesExport(context, board);
  if (choice == null || !context.mounted) return;
  if (choice.papers) return exportPapers(context, group.name, papers);
  final stage = board.stages.where((s) => s.id == choice.stageId).firstOrNull;
  await _share(
    context,
    [
      '${AppStrings.xlsGrades} ${group.name}',
      if (stage != null) stage.name,
      year.name,
    ].join(' - '),
    ExcelService.competitionGradesWorkbook(board, stageId: choice.stageId),
  );
}

/// Asks which of [papers], then shares a sheet for each.
Future<void> exportPapers(
    BuildContext context, String name, List<Competition> papers) async {
  final session = context.read<SessionController>();
  final picked = await showModalBottomSheet<List<Competition>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ExportPickerSheet(competitions: papers),
  );
  if (picked == null || picked.isEmpty || !context.mounted) return;
  final names = {
    for (final c in session.visibleClasses) c.classId: c.className,
  };
  final children = await const ChildRepository().all(includeInactive: true);
  final marks = await const CompetitionRepository()
      .marksFor([for (final c in picked) c.id]);
  if (!context.mounted) return;
  await _share(
    context,
    '${AppStrings.xlsGrades} $name',
    ExcelService.competitionsWorkbook(
      competitions: picked,
      children: children,
      marks: marks,
      classNameOf: (id) => names[id] ?? AppStrings.unknown,
    ),
  );
}

Future<void> _share(BuildContext context, String name, List<int> bytes) async {
  await FileService.saveAndShare(
    fileName: FileService.xlsxName(name),
    bytes: bytes,
    shareText: name,
  );
  if (context.mounted) Ui.success(context, AppStrings.exportDone);
}

/// Null when closed without choosing.
Future<GradesExport?> chooseGradesExport(
        BuildContext context, CompetitionBoard board) =>
    showModalBottomSheet<GradesExport>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExportSheet(board: board),
    );

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.board});

  final CompetitionBoard board;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  bool _stages = false;

  void _choose(GradesExport export) => Navigator.of(context).pop(export);

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  AppStrings.competitionExportTitle,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              _option(
                Icons.table_chart_rounded,
                AppColors.success,
                AppStrings.competitionWhole,
                AppStrings.competitionExportYearHint,
                () => _choose(const GradesExport.all()),
              ),
              _option(
                Icons.filter_1_rounded,
                AppColors.navy,
                AppStrings.competitionExportStage,
                AppStrings.competitionExportStageHint,
                () => setState(() => _stages = !_stages),
              ),
              if (_stages)
                for (final s in widget.board.stages)
                  if (widget.board.papersOf(s.id).isNotEmpty)
                    ListTile(
                      contentPadding:
                          const EdgeInsetsDirectional.only(start: 72, end: 16),
                      title: Text(s.name),
                      onTap: () => _choose(GradesExport.stage(s.id)),
                    ),
              _option(
                Icons.checklist_rounded,
                AppColors.gold,
                AppStrings.competitionExportPapers,
                AppStrings.competitionExportPapersHint,
                () => _choose(const GradesExport.papers()),
              ),
            ],
          ),
        ),
      );

  Widget _option(IconData icon, Color color, String title, String hint,
          VoidCallback onTap) =>
      ListTile(
        onTap: onTap,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        subtitle: Text(hint,
            style: const TextStyle(fontSize: 13, color: AppColors.muted)),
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
                        '${AppDateUtils.formatWeekdayMonth(c.weekDate)} • '
                        '${AppStrings.competitionOutOf(c.maxMark)}'),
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
