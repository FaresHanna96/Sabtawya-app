import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/online_action.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/date_picker.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/models/competition_setup.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_planner.dart';

/// Adds a paper to [year], or edits [competition]: its name, stage and full
/// mark. Its Saturday comes from its place in the order, and is shown with
/// the papers it moves before saving.
class CompetitionFormScreen extends StatefulWidget {
  const CompetitionFormScreen({
    super.key,
    required this.year,
    this.competition,
    this.stageId,
  });

  final AttendanceYear year;
  final Competition? competition;

  /// The stage chosen when the form opens; the last one when null.
  final String? stageId;

  bool get isEdit => competition != null;

  @override
  State<CompetitionFormScreen> createState() => _CompetitionFormScreenState();
}

class _CompetitionFormScreenState extends State<CompetitionFormScreen> {
  static const _repository = CompetitionRepository();

  /// The stage list's value for «مرحلة جديدة».
  static const _newStage = '';

  final _formKey = GlobalKey<FormState>();
  final _sectionKey = GlobalKey<AsyncSectionState<CompetitionPlanner>>();
  late final _title =
      TextEditingController(text: widget.competition?.title ?? '');
  late final _maxMark =
      TextEditingController(text: '${widget.competition?.maxMark ?? 10}');
  final _stageName = TextEditingController();

  /// Something was changed and not saved yet: leaving asks first.
  bool _dirty = false;

  /// Null until picked: the stage the form opened with.
  String? _stage;

  /// The year's first Saturday, when picked here.
  DateTime? _first;

  /// On its turn, though that Saturday is gone (see [CompetitionPlanner.put]).
  bool _inTurn = false;

  String? get _id => widget.competition?.id;

  @override
  void dispose() {
    _title.dispose();
    _maxMark.dispose();
    _stageName.dispose();
    super.dispose();
  }

  Future<CompetitionPlanner> _load() => _repository.planner(widget.year.id);

  String _stageOf(CompetitionPlanner planner) {
    final stages = planner.setup.stages;
    bool exists(String? id) => stages.any((s) => s.id == id);
    if (_stage == _newStage || exists(_stage)) return _stage!;
    final opened = widget.competition?.stageId ?? widget.stageId;
    if (exists(opened)) return opened!;
    return stages.isEmpty ? _newStage : stages.last.id!;
  }

  bool _asksFirst(CompetitionPlanner planner) =>
      planner.asksFirstSaturday(_id) &&
      !planner.setup.unstaged.any((p) => p.id == _id && p.hasMarks);

  DateTime _firstOf(CompetitionPlanner planner) =>
      _first ??
      planner.setup.papers.firstOrNull?.date ??
      planner.nextFree(DateTime.now());

  PlannedPaper? _plan(CompetitionPlanner planner, {bool? inTurn}) {
    final stage = _stageOf(planner);
    return planner.put(
      paperId: _id,
      title: _title.text,
      maxMark: int.tryParse(_maxMark.text.trim()) ?? 10,
      stageId: stage == _newStage ? null : stage,
      newStage: stage == _newStage ? _stageName.text : null,
      first: _asksFirst(planner) ? _firstOf(planner) : null,
      inTurn: inTurn ?? _inTurn,
    );
  }

  Future<void> _pickFirst(CompetitionPlanner planner) async {
    final now = _firstOf(planner);
    final from = widget.year.startDate;
    final to = widget.year.endDate;
    final picked = await pickDate(
      context: context,
      initialDate: now,
      firstDate: now.isBefore(from) ? now : from,
      lastDate: now.isAfter(to) ? now : to,
      helpText: AppStrings.competitionFirstSaturday,
      selectable: (d) => AppDateUtils.isSameDay(d, now) || planner.isFree(d),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dirty = true;
      _first = picked;
    });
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
      Navigator.of(context).pop(true);
    } else if (ConnectivityService.instance.isOnline) {
      // Someone may have changed the papers: what is typed stays, and the
      // dates shown become the ones as they are now.
      await _sectionKey.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return UnsavedChangesGuard(
      dirty: _dirty,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.isEdit
              ? AppStrings.editCompetition
              : AppStrings.addCompetition),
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
  }

  Widget _form(CompetitionPlanner planner) {
    final stage = _stageOf(planner);
    return Form(
      key: _formKey,
      onChanged: () => setState(() => _dirty = true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          TextFormField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: AppStrings.competitionTitle,
              prefixIcon: Icon(Icons.emoji_events_outlined),
            ),
            validator: (v) => (v?.trim().isEmpty ?? true)
                ? AppStrings.competitionTitleRequired
                : null,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            // Rebuilt when the stages come again without the chosen one.
            key: ValueKey((stage, planner.setup.version)),
            initialValue: stage,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: AppStrings.competitionStage,
              prefixIcon: Icon(Icons.layers_outlined),
            ),
            items: [
              for (final s in planner.setup.stages)
                DropdownMenuItem(value: s.id, child: Text(s.name)),
              const DropdownMenuItem(
                value: _newStage,
                child: Text(AppStrings.competitionNewStage),
              ),
            ],
            onChanged: (v) => setState(() {
              _dirty = true;
              _stage = v;
              _inTurn = false;
            }),
          ),
          if (stage == _newStage) ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: _stageName,
              decoration: const InputDecoration(
                labelText: AppStrings.competitionStageName,
                prefixIcon: Icon(Icons.edit_outlined),
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? AppStrings.competitionStageNameRequired
                  : null,
            ),
          ],
          const SizedBox(height: 16),
          TextFormField(
            controller: _maxMark,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: AppStrings.competitionMaxMark,
              prefixIcon: Icon(Icons.star_border_outlined),
              helperText: '1 – 100',
            ),
            validator: (v) {
              final n = int.tryParse(v?.trim() ?? '');
              if (n == null || n < 1 || n > 100) {
                return '${AppStrings.competitionMaxMark}: 1–100';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          _MaxMarkPresets(
            current: int.tryParse(_maxMark.text) ?? 10,
            onSelect: (v) => setState(() {
              _dirty = true;
              _maxMark.text = '$v';
            }),
          ),
          const SizedBox(height: 20),
          ..._date(planner),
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

  /// The paper's Saturday, what it moves, and the choice when there is one.
  List<Widget> _date(CompetitionPlanner planner) {
    final planned = _plan(planner);
    if (planned == null) {
      return const [
        _Note(
          icon: Icons.event_busy_outlined,
          color: AppColors.danger,
          text: AppStrings.competitionNoRoom,
        ),
      ];
    }
    final asksFirst = _asksFirst(planner);
    final soon = asksFirst ? null : _plan(planner, inTurn: false);
    final turn = asksFirst ? null : _plan(planner, inTurn: true);
    final choice = soon != null && turn != null && soon.date != turn.date;
    return [
      if (asksFirst)
        InkWell(
          onTap: () => _pickFirst(planner),
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: AppStrings.competitionFirstSaturday,
              prefixIcon: Icon(Icons.calendar_today_outlined),
              suffixIcon: Icon(Icons.edit_calendar_outlined, size: 20),
            ),
            child: Text(
              AppDateUtils.formatWeekdayMonth(planned.date),
              style: const TextStyle(fontSize: 15),
            ),
          ),
        )
      else if (choice) ...[
        const Text(
          AppStrings.competitionTurnGone,
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (date, inTurn) in [
              (turn.date, true),
              (soon.date, false),
            ])
              ChoiceChip(
                label: Text(AppDateUtils.formatWeekdayMonth(date)),
                selected: _inTurn == inTurn,
                selectedColor: AppColors.navy.withValues(alpha: 0.15),
                onSelected: (_) => setState(() {
                  _dirty = true;
                  _inTurn = inTurn;
                }),
              ),
          ],
        ),
      ] else
        _Note(
          icon: Icons.calendar_today_outlined,
          color: AppColors.navy,
          text: AppStrings.competitionHeldOn(
              AppDateUtils.formatWeekdayMonth(planned.date)),
        ),
      if (_id != null && planner.isFirst(_id!) && planner.hasMarks) ...[
        const SizedBox(height: 6),
        const Text(
          AppStrings.competitionDateLocked,
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
      ],
      if (planned.moved.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Moved(moved: planned.moved),
      ],
    ];
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      );
}

/// The other papers whose Saturday changes, the first few by name.
class _Moved extends StatelessWidget {
  const _Moved({required this.moved});

  final List<({SetupPaper paper, DateTime from, DateTime to})> moved;

  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 13, height: 1.6, color: AppColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          AppStrings.competitionWillMove,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        for (final m in moved.take(_shown))
          Text(
            '${m.paper.title}: ${AppDateUtils.formatWeekdayMonth(m.to)}',
            style: style,
          ),
        if (moved.length > _shown)
          Text(AppStrings.competitionsMore(moved.length - _shown),
              style: style),
      ],
    );
  }
}

class _MaxMarkPresets extends StatelessWidget {
  const _MaxMarkPresets({required this.current, required this.onSelect});

  final int current;
  final void Function(int) onSelect;

  static const _presets = [5, 10, 20, 50, 100];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: _presets.map((v) {
        final selected = current == v;
        return ChoiceChip(
          label: Text('$v'),
          selected: selected,
          selectedColor: AppColors.navy.withValues(alpha: 0.15),
          onSelected: (_) => onSelect(v),
        );
      }).toList(),
    );
  }
}
