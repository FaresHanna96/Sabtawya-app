import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/competition_board.dart';

/// What to export: the whole year, one stage, or papers picked one by one.
@immutable
class GradesExport {
  const GradesExport.year()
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

/// Null when closed without choosing. A year with nothing in its stages has
/// only its papers to export, so nothing is asked.
Future<GradesExport?> chooseGradesExport(
    BuildContext context, CompetitionBoard board) async {
  if (board.papersOf(null).isEmpty) return const GradesExport.papers();
  return showModalBottomSheet<GradesExport>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ExportSheet(board: board),
  );
}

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
                AppStrings.competitionWholeYear,
                AppStrings.competitionExportYearHint,
                () => _choose(const GradesExport.year()),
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
