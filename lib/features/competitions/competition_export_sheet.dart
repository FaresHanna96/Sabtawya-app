import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/export_sheet.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/celebration_slides.dart';
import '../../data/services/competition_board.dart';
import '../../data/services/excel_service.dart';
import '../../data/services/file_service.dart';
import '../../state/session_controller.dart';

/// What to export: the marks of all of it, of one stage or of papers picked
/// one by one, or the slides to celebrate with.
@immutable
class GradesExport {
  const GradesExport.all()
      : stageId = null,
        papers = false,
        slides = false;
  const GradesExport.stage(String this.stageId)
      : papers = false,
        slides = false;
  const GradesExport.papers()
      : stageId = null,
        papers = true,
        slides = false;
  const GradesExport.slides(this.stageId)
      : papers = false,
        slides = true;

  final String? stageId;
  final bool papers;
  final bool slides;

  @override
  bool operator ==(Object other) =>
      other is GradesExport &&
      other.stageId == stageId &&
      other.papers == papers &&
      other.slides == slides;

  @override
  int get hashCode => Object.hash(stageId, papers, slides);
}

/// Asks what to export of [group], then shares it.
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
  String named(String what) => [
        '$what ${group.name}',
        if (stage != null) stage.name,
        year.name,
      ].join(' - ');
  if (choice.slides) {
    final bytes = CelebrationSlides.build(board,
        competition: group.name, year: year.name, stageId: choice.stageId);
    if (bytes == null) {
      Ui.info(context, AppStrings.celebrationNobody);
      return;
    }
    await FileService.saveAndSharePptx(
        name: named(AppStrings.celebrationExport), bytes: bytes);
    if (context.mounted) Ui.success(context, AppStrings.exportDone);
    return;
  }
  await _share(
    context,
    named(AppStrings.xlsGrades),
    ExcelService.competitionGradesWorkbook(board, stageId: choice.stageId),
  );
}

/// Asks which of [papers], then shares a sheet for each.
Future<void> exportPapers(
    BuildContext context, String name, List<Competition> papers) async {
  final session = context.read<SessionController>();
  final picked = await showModalBottomSheet<List<Competition>>(
    context: context,
    useRootNavigator: true,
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
    ExportSheet.show(context, (_) => _GradesExportSheet(board: board));

class _GradesExportSheet extends StatefulWidget {
  const _GradesExportSheet({required this.board});

  final CompetitionBoard board;

  @override
  State<_GradesExportSheet> createState() => _GradesExportSheetState();
}

class _GradesExportSheetState extends State<_GradesExportSheet> {
  GradesExport _export = const GradesExport.all();

  /// A stage is in a file once it has something to put there: أجزاء for the
  /// sheet, marks for the slides.
  List<CompetitionStage> _stagesFor({required bool slides}) => [
        for (final s in widget.board.stages)
          if ((slides ? widget.board.countedIn(s.id) : widget.board.papersOf(s.id))
              .isNotEmpty)
            s,
      ];

  void _selectKind(int kind) {
    final slides = kind == 1;
    final stageId = _stagesFor(slides: slides)
        .where((s) => s.id == _export.stageId)
        .firstOrNull
        ?.id;
    setState(() => _export = slides
        ? GradesExport.slides(stageId)
        : stageId == null
            ? const GradesExport.all()
            : GradesExport.stage(stageId));
  }

  @override
  Widget build(BuildContext context) {
    final slides = _export.slides;
    final anyMarks = widget.board.countedIn(null).isNotEmpty;
    return ExportSheet(
      kinds: [
        const ExportKind.sheet(title: AppStrings.gradesExportSheet),
        ExportKind(
          icon: Icons.emoji_events_rounded,
          color: AppColors.warning,
          title: AppStrings.celebrationExport,
          format: 'PowerPoint',
          unavailable: anyMarks ? null : AppStrings.celebrationNobody,
        ),
      ],
      selected: slides ? 1 : 0,
      onSelect: _selectKind,
      action: _export.papers
          ? AppStrings.exportCompetitionsHint
          : slides
              ? AppStrings.exportMakeSlides
              : AppStrings.exportMakeSheet,
      onAction: () => Navigator.of(context).pop(_export),
      children: [
        const SizedBox(height: 18),
        const Text(
          AppStrings.exportWhich,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _part(
              AppStrings.competitionWhole,
              slides
                  ? const GradesExport.slides(null)
                  : const GradesExport.all(),
            ),
            for (final s in _stagesFor(slides: slides))
              _part(
                s.name,
                slides ? GradesExport.slides(s.id) : GradesExport.stage(s.id),
              ),
            if (!slides)
              _part(AppStrings.competitionExportPapers,
                  const GradesExport.papers()),
          ],
        ),
      ],
    );
  }

  Widget _part(String name, GradesExport export) => ChoiceChip(
        label: Text(name),
        selected: export == _export,
        selectedColor: AppColors.navy.withValues(alpha: 0.15),
        onSelected: (_) => setState(() => _export = export),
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
