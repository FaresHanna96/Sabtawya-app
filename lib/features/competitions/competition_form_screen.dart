import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/online_action.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_planner.dart';
import 'competition_create_screen.dart';
import 'competition_plan_notes.dart';

/// Adds a paper at the end of a stage, or edits [paper]: its name, day and
/// full mark, all filled already. Pops with the edited paper.
class CompetitionFormScreen extends StatefulWidget {
  const CompetitionFormScreen({
    super.key,
    required this.yearId,
    required this.stageId,
    this.paper,
  });

  final String yearId;
  final String stageId;
  final Competition? paper;

  @override
  State<CompetitionFormScreen> createState() => _CompetitionFormScreenState();
}

class _CompetitionFormScreenState extends State<CompetitionFormScreen> {
  static const _repository = CompetitionRepository();

  final _formKey = GlobalKey<FormState>();
  final _sectionKey = GlobalKey<AsyncSectionState<_Loaded>>();
  late final _title = TextEditingController(text: widget.paper?.title);
  late final _maxMark =
      TextEditingController(text: '${widget.paper?.maxMark ?? 10}');

  DateTime? _day;
  bool _dirty = false;

  String? get _id => widget.paper?.id;

  @override
  void dispose() {
    _title.dispose();
    _maxMark.dispose();
    super.dispose();
  }

  Future<_Loaded> _load() async {
    final planner = _repository.planner(widget.yearId);
    final years = _repository.yearsWithPapers();
    await Future.wait([planner, years]);
    final loaded = (
      planner: await planner,
      year: (await years).firstWhere((y) => y.id == widget.yearId),
    );
    final group = loaded.planner.setup.groups
        .where((g) => g.stages.any((s) => s.id == widget.stageId))
        .firstOrNull;
    if (group == null || (_id != null && loaded.planner.paper(_id) == null)) {
      throw AppFailure(AppStrings.competitionPaperGone);
    }
    if (_title.text.isEmpty && !_dirty) {
      _title.text =
          AppStrings.competitionPaperNumber(group.papers.length + 1);
    }
    return loaded;
  }

  bool _canHold(CompetitionPlanner planner, DateTime day) =>
      planner.canHold(day, stageId: widget.stageId, paperId: _id);

  /// The chosen day, unless someone took it since.
  DateTime _dayIn(CompetitionPlanner planner) {
    final chosen = _day;
    return chosen != null && _canHold(planner, chosen)
        ? chosen
        : planner.dayFor(stageId: widget.stageId, paperId: _id);
  }

  PlannedChange? _plan(CompetitionPlanner planner) => planner.putPaper(
        paperId: _id,
        stageId: widget.stageId,
        title: _title.text,
        maxMark: int.tryParse(_maxMark.text.trim()) ?? 0,
        day: _dayIn(planner),
      );

  Future<void> _save(CompetitionPlanner planner) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final planned = _plan(planner);
    final saved = await runOnline(
      context,
      () async {
        if (planned == null) throw AppFailure(AppStrings.competitionNoRoom);
        await _repository.saveSetup(widget.yearId, planned.setup);
      },
      offlineMessage: AppStrings.needsConnection,
    );
    if (!mounted) return;
    if (saved) {
      final put = planned!.added.single;
      Navigator.of(context).pop(widget.paper?.copyWith(
          title: put.title, maxMark: put.maxMark, weekDate: put.date));
    } else if (ConnectivityService.instance.isOnline) {
      // Someone may have changed the year: what is typed stays, and the day
      // is checked again.
      await _sectionKey.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
        dirty: _dirty,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_id == null
                ? AppStrings.competitionNewPaper
                : AppStrings.competitionEditPaper),
          ),
          body: SafeArea(
            child: AsyncSection<_Loaded>(
              key: _sectionKey,
              load: _load,
              enableRefresh: false,
              builder: (context, loaded, _) =>
                  _form(loaded.planner, loaded.year),
            ),
          ),
        ),
      );

  Widget _form(CompetitionPlanner planner, AttendanceYear year) {
    final locked = planner.paper(_id)?.hasMarks ?? false;
    return Form(
      key: _formKey,
      onChanged: () => setState(() => _dirty = true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: AppStrings.paperName),
            validator: (v) => (v?.trim().isEmpty ?? true)
                ? AppStrings.paperNameRequired
                : null,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: SaturdayField(
                  label: AppStrings.paperDay,
                  day: _dayIn(planner),
                  year: year,
                  selectable: (d) => _canHold(planner, d),
                  onPick: locked
                      ? null
                      : (day) => setState(() {
                            _dirty = true;
                            _day = day;
                          }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: MaxMarkField(controller: _maxMark)),
            ],
          ),
          if (locked)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                AppStrings.competitionDateLocked,
                style: TextStyle(fontSize: 13),
              ),
            ),
          PlanNotes(planned: _plan(planner), year: year),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _save(planner),
            icon: const Icon(Icons.check),
            label: const Text(AppStrings.save),
          ),
        ],
      ),
    );
  }
}

typedef _Loaded = ({CompetitionPlanner planner, AttendanceYear year});
