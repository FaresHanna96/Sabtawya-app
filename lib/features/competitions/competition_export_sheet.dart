import 'package:flutter/foundation.dart';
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

/// What to export, the marks or the slides to celebrate with: of [stageIds]
/// (all of it when empty), or of papers picked one by one.
@immutable
class GradesExport {
  const GradesExport({
    this.stageIds = const {},
    this.papers = false,
    this.slides = false,
  });

  final Set<String> stageIds;
  final bool papers;
  final bool slides;

  @override
  bool operator ==(Object other) =>
      other is GradesExport &&
      setEquals(other.stageIds, stageIds) &&
      other.papers == papers &&
      other.slides == slides;

  @override
  int get hashCode =>
      Object.hash(Object.hashAllUnordered(stageIds), papers, slides);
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
  if (choice.papers && !choice.slides) {
    return exportPapers(context, group.name, papers);
  }
  String named(String what, [List<Competition>? picked]) => [
        '$what ${group.name}',
        if (choice.stageIds.isNotEmpty)
          AppStrings.stagesNamed([
            for (final s in board.stages)
              if (choice.stageIds.contains(s.id)) s.name,
          ]),
        if (picked != null) AppStrings.papersCountLabel(picked.length),
        year.name,
      ].join(' - ');
  if (choice.slides) {
    // A جزء with no marks has nobody to celebrate.
    final picked =
        choice.papers ? await _pickPapers(context, board.countedIn(null)) : null;
    if (!context.mounted || (choice.papers && picked == null)) return;
    final bytes = CelebrationSlides.build(board,
        competition: group.name,
        year: year.name,
        stageIds: choice.stageIds,
        papers: picked);
    if (bytes == null) {
      Ui.info(context, AppStrings.celebrationNobody);
      return;
    }
    await FileService.saveAndSharePptx(
        name: named(AppStrings.celebrationExport, picked), bytes: bytes);
    if (context.mounted) Ui.success(context, AppStrings.exportDone);
    return;
  }
  await _share(
    context,
    named(AppStrings.xlsGrades),
    ExcelService.competitionGradesWorkbook(board, stageIds: choice.stageIds),
  );
}

/// Null when closed without choosing.
Future<List<Competition>?> _pickPapers(
        BuildContext context, List<Competition> papers) =>
    showModalBottomSheet<List<Competition>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExportPickerSheet(competitions: papers),
    );

/// Asks which of [papers], then shares a sheet for each.
Future<void> exportPapers(
    BuildContext context, String name, List<Competition> papers) async {
  final session = context.read<SessionController>();
  final picked = await _pickPapers(context, papers);
  if (picked == null || !context.mounted) return;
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
  Set<String> _stageIds = const {};
  bool _papers = false;
  bool _slides = false;

  late final _stages = [
    for (final s in widget.board.stages)
      if (widget.board.papersOf(s.id).isNotEmpty) s,
  ];

  /// None chosen, or every one, is the whole competition.
  void _toggle(String id) => setState(() {
        final chosen = _stageIds.contains(id)
            ? _stageIds.difference({id})
            : {..._stageIds, id};
        _stageIds = chosen.length == _stages.length ? const {} : chosen;
        _papers = false;
      });

  @override
  Widget build(BuildContext context) {
    final anyMarks = widget.board.countedIn(null).isNotEmpty;
    final nothing = _slides &&
        !_papers &&
        !widget.board
            .papersIn(_stageIds)
            .any((p) => widget.board.hasMarks(p.id));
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
      selected: _slides ? 1 : 0,
      onSelect: (i) => setState(() => _slides = i == 1),
      action: _papers
          ? AppStrings.exportCompetitionsHint
          : _slides
              ? AppStrings.exportMakeSlides
              : AppStrings.exportMakeSheet,
      onAction: nothing
          ? null
          : () => Navigator.of(context).pop(GradesExport(
              stageIds: _stageIds, papers: _papers, slides: _slides)),
      children: [
        const SizedBox(height: 18),
        const Text(
          AppStrings.exportWhich,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        if (_stages.length > 1)
          const Text(
            AppStrings.exportManyStages,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _part(
              AppStrings.competitionWhole,
              !_papers && _stageIds.isEmpty,
              () => setState(() {
                _stageIds = const {};
                _papers = false;
              }),
            ),
            // One stage alone is the whole competition.
            if (_stages.length > 1)
              for (final s in _stages)
                _part(s.name, _stageIds.contains(s.id), () => _toggle(s.id)),
            _part(
              AppStrings.competitionExportPapers,
              _papers,
              () => setState(() {
                _stageIds = const {};
                _papers = true;
              }),
            ),
          ],
        ),
        if (nothing)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              AppStrings.exportStageNoMarks,
              style: TextStyle(fontSize: 13, color: AppColors.warningText),
            ),
          ),
      ],
    );
  }

  Widget _part(String name, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(name),
        selected: selected,
        selectedColor: AppColors.navy.withValues(alpha: 0.15),
        onSelected: (_) => onTap(),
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
