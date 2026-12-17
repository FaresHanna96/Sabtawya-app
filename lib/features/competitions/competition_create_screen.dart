import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/online_action.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/models/competition_setup.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_planner.dart';
import 'competition_actions.dart';
import 'competition_plan_notes.dart';

/// A stage being made: its name, how many papers, and those given a name.
class _Draft {
  _Draft(String name, this.papers) : name = TextEditingController(text: name);

  final TextEditingController name;
  int papers;

  /// By place, kept when the number goes down and up again.
  final titles = <int, String>{};
}

/// «مسابقة جديدة»: its name, the first Saturday, and how many papers in each
/// stage. All its papers are made together, one each Saturday. With [group],
/// «مرحلة جديدة» at its end.
class CompetitionCreateScreen extends StatefulWidget {
  const CompetitionCreateScreen({super.key, required this.year, this.group});

  final AttendanceYear year;
  final CompetitionGroup? group;

  @override
  State<CompetitionCreateScreen> createState() =>
      _CompetitionCreateScreenState();
}

class _CompetitionCreateScreenState extends State<CompetitionCreateScreen> {
  static const _repository = CompetitionRepository();
  static const _mostPapers = 40;

  final _formKey = GlobalKey<FormState>();
  final _sectionKey = GlobalKey<AsyncSectionState<CompetitionPlanner>>();
  final _name = TextEditingController();
  final _maxMark = TextEditingController(text: '10');

  /// Null until the year is read.
  List<_Draft>? _stages;

  /// Removed, but still on the screen until it is drawn again.
  final _removed = <_Draft>[];
  DateTime? _first;
  bool _dirty = false;
  bool _days = false;

  @override
  void dispose() {
    _name.dispose();
    _maxMark.dispose();
    for (final s in [...?_stages, ..._removed]) {
      s.name.dispose();
    }
    super.dispose();
  }

  SetupGroup? _groupIn(CompetitionPlanner planner) => planner.setup.groups
      .where((g) => g.id == widget.group?.id)
      .firstOrNull;

  Future<CompetitionPlanner> _load() async {
    final planner = await _repository.planner(widget.year.id);
    final group = _groupIn(planner);
    if (widget.group != null && group == null) {
      throw AppFailure(AppStrings.competitionGone);
    }
    _stages ??= [
      _Draft(
        AppStrings.competitionStageNumber((group?.stages.length ?? 0) + 1),
        group?.stages.lastOrNull?.papers.length.clamp(1, _mostPapers) ?? 4,
      ),
    ];
    return planner;
  }

  void _change(VoidCallback change) => setState(() {
        _dirty = true;
        change();
      });

  int get _count => _stages!.fold(0, (sum, s) => sum + s.papers);

  int get _max => int.tryParse(_maxMark.text.trim()) ?? 0;

  /// The chosen first Saturday, unless someone took it since.
  DateTime _firstIn(CompetitionPlanner planner) {
    final chosen = _first;
    return chosen != null && planner.canStart(chosen, widget.group?.id)
        ? chosen
        : planner.startOf(widget.group?.id);
  }

  PlannedChange? _plan(CompetitionPlanner planner) {
    // Numbered through the whole competition.
    var number = _groupIn(planner)?.papers.length ?? 0;
    final stages = <SetupStage>[];
    for (final s in _stages!) {
      stages.add(SetupStage(name: s.name.text, papers: [
        for (var i = 0; i < s.papers; i++)
          SetupPaper(
            title: s.titles[i] ??
                AppStrings.competitionPaperNumber(number + i + 1),
            maxMark: _max,
          ),
      ]));
      number += s.papers;
    }
    final first = _firstIn(planner);
    final group = widget.group;
    return group == null
        ? planner.addGroup(name: _name.text, stages: stages, first: first)
        : planner.addStage(
            groupId: group.id, stage: stages.single, first: first);
  }

  Future<void> _save(CompetitionPlanner planner) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final saved = await runOnline(
      context,
      () async {
        final planned = _plan(planner);
        if (planned == null) throw AppFailure(AppStrings.competitionNoRoom);
        await _repository.saveSetup(widget.year.id, planned.setup);
      },
      offlineMessage: AppStrings.needsConnection,
    );
    if (!mounted) return;
    if (saved) {
      Ui.success(
          context,
          widget.group == null
              ? AppStrings.competitionCreated
              : AppStrings.saved);
      Navigator.of(context).pop();
    } else if (ConnectivityService.instance.isOnline) {
      // Someone may have changed the year: what is typed stays, on the
      // Saturdays free now.
      await _sectionKey.currentState?.reload();
    }
  }

  static String? Function(String?) _needed(String message) =>
      (v) => (v?.trim().isEmpty ?? true) ? message : null;

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
        dirty: _dirty,
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.group == null
                ? AppStrings.competitionNew
                : AppStrings.competitionNewStage),
          ),
          body: SafeArea(
            child: AsyncSection<CompetitionPlanner>(
              key: _sectionKey,
              load: _load,
              enableRefresh: false,
              builder: (context, planner, _) => _form(planner),
            ),
          ),
        ),
      );

  Widget _form(CompetitionPlanner planner) {
    final planned = _plan(planner);
    final stages = _stages!;
    var from = 0;
    return Form(
      key: _formKey,
      onChanged: () => setState(() => _dirty = true),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.group == null) ...[
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: AppStrings.competitionName,
                      hintText: AppStrings.competitionNameHint,
                      prefixIcon: Icon(Icons.emoji_events_outlined),
                    ),
                    validator: _needed(AppStrings.competitionNameRequired),
                  ),
                  const SizedBox(height: 16),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: SaturdayField(
                        label: AppStrings.competitionFirstSaturday,
                        day: _firstIn(planner),
                        year: widget.year,
                        selectable: (d) =>
                            planner.canStart(d, widget.group?.id),
                        onPick: (day) => _change(() => _first = day),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: MaxMarkField(controller: _maxMark)),
                  ],
                ),
                for (final (i, s) in stages.indexed) ...[
                  const SizedBox(height: 12),
                  _stageCard(
                    s,
                    i,
                    planned?.added.sublist(from, from += s.papers),
                  ),
                ],
                if (widget.group == null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => _change(() => stages.add(_Draft(
                            AppStrings.competitionStageNumber(
                                stages.length + 1),
                            stages.last.papers,
                          ))),
                      icon: const Icon(Icons.add),
                      label: const Text(AppStrings.competitionAddStage),
                    ),
                  ),
                PlanNotes(planned: planned, year: widget.year),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => _save(planner),
                child: Text(widget.group == null
                    ? AppStrings.competitionCreate(_count)
                    : AppStrings.competitionCreateStage(_count)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stageCard(_Draft stage, int index, List<SetupPaper>? papers) => Card(
        key: ObjectKey(stage),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: stage.name,
                      decoration: const InputDecoration(
                        labelText: AppStrings.competitionStageName,
                        isDense: true,
                      ),
                      validator:
                          _needed(AppStrings.competitionStageNameRequired),
                    ),
                  ),
                  if (_stages!.length > 1)
                    IconButton(
                      tooltip: AppStrings.deleteStage,
                      onPressed: () => _change(() {
                        _removed.add(stage);
                        _stages!.removeAt(index);
                      }),
                      icon: const Icon(Icons.close_rounded,
                          color: AppColors.muted),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      AppStrings.competitionPapersNumber,
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: AppStrings.competitionFewerPapers,
                    onPressed: stage.papers > 1
                        ? () => _change(() => stage.papers--)
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${stage.papers}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: AppStrings.competitionMorePapers,
                    onPressed: stage.papers < _mostPapers
                        ? () => _change(() => stage.papers++)
                        : null,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (papers != null) ..._papers(stage, papers),
            ],
          ),
        ),
      );

  /// From when to when, and each paper's day and name when asked for.
  List<Widget> _papers(_Draft stage, List<SetupPaper> papers) => [
        InkWell(
          onTap: () => setState(() => _days = !_days),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    papers.length == 1
                        ? dayMonth(papers.first.date!)
                        : AppStrings.competitionsFromTo(
                            dayMonth(papers.first.date!),
                            dayMonth(papers.last.date!),
                          ),
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
                const Flexible(
                  child: Text(
                    AppStrings.competitionPaperDays,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: AppColors.navy),
                  ),
                ),
                Icon(
                  _days
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: AppColors.navy,
                ),
              ],
            ),
          ),
        ),
        if (_days) ...[
          const Text(
            AppStrings.competitionPaperDaysHint,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          for (final (i, p) in papers.indexed)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(p.title, style: const TextStyle(fontSize: 15)),
              subtitle: Text(AppDateUtils.formatWeekdayMonth(p.date!)),
              trailing: const Icon(Icons.edit_outlined,
                  size: 18, color: AppColors.muted),
              onTap: () async {
                final name =
                    await askName(context, AppStrings.paperName, p.title);
                if (name != null && name != p.title && mounted) {
                  _change(() => stage.titles[i] = name);
                }
              },
            ),
        ],
      ];
}

/// «الدرجة من», 1 to 100.
class MaxMarkField extends StatelessWidget {
  const MaxMarkField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        decoration:
            const InputDecoration(labelText: AppStrings.competitionMaxMark),
        validator: (v) {
          final n = int.tryParse(v?.trim() ?? '');
          return n == null || n < 1 || n > 100 ? '1 – 100' : null;
        },
      );
}
