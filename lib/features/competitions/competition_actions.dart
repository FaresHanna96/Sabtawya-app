import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/online_action.dart';
import '../../core/utils/ui.dart';
import '../../data/models/competition.dart';
import '../../data/models/competition_setup.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_planner.dart';

// What the ⋮ menus of «المسابقات» do. Each reads the year from the server
// first, so what is asked about is what is there now; a change saved by
// someone else in between is refused by the server.

const _repository = CompetitionRepository();

/// A line of a ⋮ menu.
typedef CompetitionMenuItem = (IconData, String, VoidCallback);

class CompetitionMenu extends StatelessWidget {
  const CompetitionMenu({super.key, required this.items});

  /// Read when the menu opens.
  final List<CompetitionMenuItem> Function() items;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
        icon: const Icon(Icons.more_vert),
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          for (final (icon, label, action) in items())
            PopupMenuItem(
              value: action,
              child: ListTile(
                leading: Icon(icon, color: _color(icon)),
                title: Text(label, style: TextStyle(color: _color(icon))),
                contentPadding: EdgeInsets.zero,
              ),
            ),
        ],
      );

  static Color? _color(IconData icon) =>
      icon == Icons.delete_outline ? AppColors.danger : null;
}

/// The year as it is on the server now; null when it can't be read.
Future<CompetitionPlanner?> _read(BuildContext context, String yearId) async {
  CompetitionPlanner? planner;
  await runOnline(
    context,
    () async => planner = await _repository.planner(yearId),
    offlineMessage: AppStrings.needsConnection,
    changes: false,
  );
  return context.mounted ? planner : null;
}

Future<bool> _save(
        BuildContext context, String yearId, CompetitionSetup setup) =>
    runOnline(
      context,
      () => _repository.saveSetup(yearId, setup),
      offlineMessage: AppStrings.needsConnection,
    );

Future<bool> _askDelete(BuildContext context, String title, String message) =>
    Ui.confirm(
      context,
      title: title,
      message: message,
      confirmLabel: AppStrings.delete,
      destructive: true,
    );

/// Moves [paper] and every later one a week. The paper on its new day, or null
/// when nothing moved.
Future<Competition?> shiftPaper(BuildContext context, Competition paper,
    {required bool later}) async {
  final planner = await _read(context, paper.yearId!);
  if (planner == null || !context.mounted) return null;
  if (planner.paper(paper.id)?.hasMarks ?? true) {
    Ui.info(context, AppStrings.competitionPaperGone);
    return null;
  }
  final dates = planner.shift(paper.id, later: later);
  if (dates == null) {
    Ui.info(
        context,
        later
            ? AppStrings.competitionNoRoom
            : AppStrings.competitionWeekTaken);
    return null;
  }
  final to = dates[paper.id]!;
  final day = AppDateUtils.formatWeekdayMonth(to);
  final others = dates.length > 1;
  final label = later ? AppStrings.postponeWeek : AppStrings.advanceWeek;
  final yes = await Ui.confirm(
    context,
    title: label,
    message: later
        ? AppStrings.competitionPostpone(paper.title, day, others, [
            for (final g in planner.setup.groups)
              if (!g.papers.any((p) => p.id == paper.id) &&
                  g.papers.any((p) => dates.containsKey(p.id)))
                g.name,
          ])
        : AppStrings.competitionAdvance(paper.title, day, others),
    confirmLabel: label,
  );
  if (!yes || !context.mounted) return null;
  final moved = await runOnline(
    context,
    () => _repository.movePapers(paper.yearId!, [
      for (final e in dates.entries)
        (id: e.key, from: planner.paper(e.key)!.date!, to: e.value),
    ]),
    offlineMessage: AppStrings.needsConnection,
  );
  return moved ? paper.copyWith(weekDate: to) : null;
}

/// True when [paper] is gone. [marks] is how many it has.
Future<bool> deletePaper(
    BuildContext context, Competition paper, int marks) async {
  CompetitionSetup? without;
  if (paper.stageId != null) {
    final planner = await _read(context, paper.yearId!);
    if (planner == null || !context.mounted) return false;
    marks = planner.paper(paper.id)?.marks ?? marks;
    without = planner.removePaper(paper.id);
  }
  final yes = await _askDelete(context, AppStrings.competitionDeletePaper,
      AppStrings.competitionDeletePaperAsk(paper.title, marks));
  if (!yes || !context.mounted) return false;
  if (without != null) return _save(context, paper.yearId!, without);
  // With marks, or outside the competitions: the admin's delete.
  return runOnline(
    context,
    () => _repository.deleteCompetition(paper.id),
    offlineMessage: AppStrings.needsConnection,
  );
}

Future<void> renameStage(BuildContext context, CompetitionStage stage) async {
  final name =
      await askName(context, AppStrings.competitionStageName, stage.name);
  if (name == null || name == stage.name || !context.mounted) return;
  final planner = await _read(context, stage.yearId);
  if (planner == null || !context.mounted) return;
  await _save(context, stage.yearId, planner.renameStage(stage.id, name));
}

Future<void> deleteStage(BuildContext context, CompetitionStage stage) async {
  final planner = await _read(context, stage.yearId);
  if (planner == null || !context.mounted) return;
  final without = planner.removeStage(stage.id);
  if (without == null) {
    Ui.info(context, AppStrings.competitionMarkedDelete);
    return;
  }
  final papers = planner.setup.stages
      .where((s) => s.id == stage.id)
      .expand((s) => s.papers)
      .length;
  final yes = await _askDelete(context, AppStrings.deleteStage,
      AppStrings.competitionDeleteStageAsk(stage.name, papers));
  if (yes && context.mounted) await _save(context, stage.yearId, without);
}

/// «قفل المرحلة», or opening it again, after asking.
Future<void> setStageClosed(BuildContext context, CompetitionStage stage,
    {required bool closed}) async {
  final yes = await Ui.confirm(
    context,
    title: closed
        ? AppStrings.competitionCloseStage
        : AppStrings.competitionReopenStage,
    message: closed
        ? AppStrings.competitionCloseStageAsk(stage.name)
        : AppStrings.competitionReopenStageAsk(stage.name),
    confirmLabel: closed
        ? AppStrings.competitionCloseStage
        : AppStrings.competitionReopenStage,
  );
  if (!yes || !context.mounted) return;
  await runOnline(
    context,
    () => _repository.setStageClosed(stage.id, closed),
    offlineMessage: AppStrings.needsConnection,
  );
}

Future<void> renameGroup(
    BuildContext context, String yearId, CompetitionGroup group) async {
  final name = await askName(context, AppStrings.competitionName, group.name);
  if (name == null || name == group.name || !context.mounted) return;
  final planner = await _read(context, yearId);
  if (planner == null || !context.mounted) return;
  await _save(context, yearId, planner.changeGroup(group.id, name: name));
}

/// True when the whole competition is gone. One with marks only the admin
/// deletes, told how many.
Future<bool> deleteGroup(
    BuildContext context, String yearId, CompetitionGroup group,
    {required bool isAdmin}) async {
  final planner = await _read(context, yearId);
  if (planner == null || !context.mounted) return false;
  final now = planner.setup.groups.where((g) => g.id == group.id).firstOrNull;
  if (now == null) return true;
  if (now.marks > 0 && !isAdmin) {
    Ui.info(context, AppStrings.competitionMarkedDelete);
    return false;
  }
  final yes = await _askDelete(
      context,
      AppStrings.deleteCompetition,
      AppStrings.competitionDeleteAsk(now.name, now.papers.length, now.marks));
  if (!yes || !context.mounted) return false;
  return runOnline(
    context,
    () => _repository.deleteGroup(planner.setup, now),
    offlineMessage: AppStrings.needsConnection,
  );
}

/// Asks for a name; null when closed without one.
Future<String?> askName(BuildContext context, String label, String name) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(label: label, name: name),
    );

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.label, required this.name});

  final String label;
  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.name.length);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.label, style: const TextStyle(fontSize: 17)),
        content: TextField(
          controller: _name,
          autofocus: true,
          onSubmitted: (_) => _done(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(AppStrings.cancel),
          ),
          ListenableBuilder(
            listenable: _name,
            builder: (context, _) => FilledButton(
              onPressed: _name.text.trim().isEmpty ? null : _done,
              child: const Text(AppStrings.save),
            ),
          ),
        ],
      );
}
