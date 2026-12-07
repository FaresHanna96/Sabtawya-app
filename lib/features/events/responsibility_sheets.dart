import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/date_picker.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';

/// A job's sheet: its state, the servant's own checklist, the notes, and (for
/// the admin) removing it. [refresh] reads the job again after each change;
/// [onHandOver] shows «سلّمها / اطلب مساعدة» when given.
Future<void> showResponsibilitySheet(
  BuildContext context, {
  required EventResponsibility job,
  required EventHubRepository repo,
  required bool canEdit,
  required bool isAdmin,
  required Future<EventResponsibility?> Function() refresh,
  required VoidCallback onChanged,
  Future<void> Function(EventResponsibility job)? onHandOver,
  bool canRemove = true,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _JobSheet(
        job: job,
        repo: repo,
        canEdit: canEdit,
        isAdmin: isAdmin,
        refresh: refresh,
        onChanged: onChanged,
        onHandOver: onHandOver,
        canRemove: canRemove,
      ),
    );

class _JobSheet extends StatefulWidget {
  const _JobSheet({
    required this.job,
    required this.repo,
    required this.canEdit,
    required this.isAdmin,
    required this.refresh,
    required this.onChanged,
    this.onHandOver,
    this.canRemove = true,
  });

  /// False for a job the activity must keep (the bus job of a trip).
  final bool canRemove;
  final EventResponsibility job;
  final EventHubRepository repo;
  final bool canEdit;
  final bool isAdmin;
  final Future<EventResponsibility?> Function() refresh;
  final VoidCallback onChanged;
  final Future<void> Function(EventResponsibility job)? onHandOver;

  @override
  State<_JobSheet> createState() => _JobSheetState();
}

class _JobSheetState extends State<_JobSheet> {
  late EventResponsibility _job = widget.job;
  late final _note = TextEditingController(text: widget.job.note ?? '');
  final _newItem = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    _newItem.dispose();
    super.dispose();
  }

  /// Runs [action], then shows the job as it is now.
  Future<void> _change(Future<void> Function() action,
      {String? successMessage}) async {
    final ok =
        await Ui.runGuarded(context, action, successMessage: successMessage);
    if (!ok || !mounted) return;
    final fresh = await widget.refresh();
    if (!mounted) return;
    if (fresh == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _job = fresh);
  }

  Future<void> _changeWho() async {
    final picked = await pickServants(
      context,
      title: AppStrings.jobChangeWho,
      hint: AppStrings.jobChangeWhoHint,
      servants: widget.repo.servants(),
      current: {for (final a in _job.assignees) a.id},
      multiple: true,
    );
    if (picked == null || !mounted) return;
    await _change(() => widget.repo.setAssignees(_job.id, picked));
  }

  /// Saves the notes, closes the sheet and says so.
  Future<void> _save() async {
    final ok = await Ui.runGuarded(
      context,
      () => widget.repo.saveNote(_job.id, _note.text),
      successMessage: AppStrings.saved,
    );
    if (!ok || !mounted) return;
    widget.onChanged();
    Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    final yes = await Ui.confirm(
      context,
      title: AppStrings.jobRemove,
      message: AppStrings.jobRemoveBody,
      destructive: true,
    );
    if (!yes || !mounted) return;
    final ok = await Ui.runGuarded(context, () => widget.repo.remove(_job.id));
    if (!ok || !mounted) return;
    widget.onChanged();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(job.title,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            [
              job.unassigned
                  ? AppStrings.jobUnassigned
                  : job.assignees.map((a) => a.name).join('، '),
              if (job.dueDate != null)
                '${AppStrings.jobDueLabel}: ${AppDateUtils.formatDate(job.dueDate!)}',
              if (job.selfAdded) AppStrings.jobSelfAdded,
            ].join(' • '),
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          if (widget.isAdmin) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('job-change-who'),
                onPressed: _changeWho,
                icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                label: const Text(AppStrings.jobChangeWho),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (widget.canEdit) _stateSegments(job) else _stateChip(job),
          const SizedBox(height: 14),
          const Text(AppStrings.jobChecklist,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          if (job.items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(AppStrings.jobNoItems,
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
          for (final item in job.items) _itemRow(item),
          if (widget.canEdit) _addItem(job),
          const SizedBox(height: 10),
          const Text(AppStrings.jobNotes,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          TextField(
            key: const Key('job-note'),
            controller: _note,
            readOnly: !widget.canEdit,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: AppStrings.jobNotesHint,
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          if (widget.canEdit) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.onHandOver != null && !widget.isAdmin)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        Navigator.of(context).pop();
                        await widget.onHandOver!(job);
                      },
                      child: const Text(AppStrings.jobHandOver,
                          textAlign: TextAlign.center),
                    ),
                  ),
                if (widget.onHandOver != null && !widget.isAdmin)
                  const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const Key('job-save'),
                    onPressed: _save,
                    child: const Text(AppStrings.jobSave),
                  ),
                ),
              ],
            ),
          ],
          if (widget.isAdmin && widget.canRemove) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _remove,
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text(AppStrings.jobRemove),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stateSegments(EventResponsibility job) {
    const labels = {
      ResponsibilityState.todo: AppStrings.jobStateTodo,
      ResponsibilityState.doing: AppStrings.jobStateDoing,
      ResponsibilityState.done: AppStrings.jobStateDone,
    };
    return SegmentedButton<ResponsibilityState>(
      showSelectedIcon: false,
      segments: [
        for (final s in ResponsibilityState.values)
          ButtonSegment(value: s, label: Text(labels[s]!)),
      ],
      selected: {job.state},
      onSelectionChanged: (s) =>
          _change(() => widget.repo.setState(job.id, s.first)),
    );
  }

  Widget _stateChip(EventResponsibility job) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Chip(
          label: Text(switch (job.state) {
            ResponsibilityState.todo => AppStrings.jobStateTodo,
            ResponsibilityState.doing => AppStrings.jobStateDoing,
            ResponsibilityState.done => AppStrings.jobStateDone,
          }),
        ),
      );

  Widget _itemRow(ResponsibilityItem item) => InkWell(
        onTap: widget.canEdit
            ? () => _change(() => widget.repo.toggleItem(item.id, !item.done))
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Icon(
                item.done ? Icons.check_box : Icons.check_box_outline_blank,
                size: 22,
                color: item.done ? AppColors.success : AppColors.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.text,
                      style: TextStyle(
                        fontSize: 14,
                        decoration:
                            item.done ? TextDecoration.lineThrough : null,
                        color: item.done ? AppColors.muted : null,
                      ),
                    ),
                    if ((item.servantName ?? '').isNotEmpty)
                      Text(
                        item.servantName!,
                        key: Key('item-servant-${item.id}'),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                  ],
                ),
              ),
              if (widget.canEdit)
                IconButton(
                  key: Key('item-give-${item.id}'),
                  tooltip: AppStrings.jobItemGive,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    item.servantId == null
                        ? Icons.person_add_alt_1_outlined
                        : Icons.person_rounded,
                    size: 20,
                    color: item.servantId == null ? null : AppColors.navy,
                  ),
                  onPressed: () => _giveItem(item),
                ),
              if (widget.canEdit)
                IconButton(
                  tooltip: AppStrings.delete,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () =>
                      _change(() => widget.repo.deleteItem(item.id)),
                ),
            ],
          ),
        ),
      );

  /// Gives a line to any servant, or takes it back from the one on it.
  Future<void> _giveItem(ResponsibilityItem item) async {
    if (item.servantId != null) {
      final take = await showModalBottomSheet<bool>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded),
                title: const Text(AppStrings.jobItemGive),
                onTap: () => Navigator.of(sheet).pop(false),
              ),
              ListTile(
                key: const Key('item-take-back'),
                leading: const Icon(Icons.person_remove_outlined),
                title: const Text(AppStrings.jobItemTakeBack),
                onTap: () => Navigator.of(sheet).pop(true),
              ),
            ],
          ),
        ),
      );
      if (take == null || !mounted) return;
      if (take) {
        await _change(() => widget.repo.setItemServant(item.id, null));
        return;
      }
    }
    final picked = await pickServants(
      context,
      title: AppStrings.jobItemGive,
      hint: AppStrings.jobItemGiveHint,
      servants: widget.repo.servants(),
      current: {if (item.servantId != null) item.servantId!},
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    await _change(() => widget.repo.setItemServant(item.id, picked.first));
  }

  Widget _addItem(EventResponsibility job) => Row(
        children: [
          Expanded(
            child: TextField(
              controller: _newItem,
              decoration: const InputDecoration(
                hintText: AppStrings.jobAddItem,
                isDense: true,
                border: UnderlineInputBorder(),
              ),
              onSubmitted: (_) => _submitItem(job),
            ),
          ),
          IconButton(
            tooltip: AppStrings.jobAddItem,
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => _submitItem(job),
          ),
        ],
      );

  Future<void> _submitItem(EventResponsibility job) async {
    final text = _newItem.text.trim();
    if (text.isEmpty) return;
    _newItem.clear();
    await _change(() => widget.repo.addItem(job.id, text, job.items.length));
  }
}

Future<void> _showFormSheet(BuildContext context, Widget child) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => child,
    );

/// The admin's sheet: a name (or a template), who is on it, an optional date.
Future<void> showAssignResponsibilitySheet(
  BuildContext context, {
  required String eventId,
  required EventHubRepository repo,
  required VoidCallback onDone,
  bool offerBus = true,
}) =>
    _showFormSheet(
      context,
      _AssignSheet(
          eventId: eventId, repo: repo, onDone: onDone, offerBus: offerBus),
    );

/// A servant adds a job for themself.
Future<void> showSelfResponsibilitySheet(
  BuildContext context, {
  required String eventId,
  required EventHubRepository repo,
  required VoidCallback onDone,
}) =>
    _showFormSheet(
      context,
      _AssignSheet(eventId: eventId, repo: repo, onDone: onDone, own: true),
    );

class _AssignSheet extends StatefulWidget {
  const _AssignSheet({
    required this.eventId,
    required this.repo,
    required this.onDone,
    this.own = false,
    this.offerBus = true,
  });

  /// The «توزيع الأتوبيسات» chip; off when the activity already has the job.
  final bool offerBus;
  final String eventId;
  final EventHubRepository repo;
  final VoidCallback onDone;
  final bool own;

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  final _title = TextEditingController();
  final _note = TextEditingController();
  final _picked = <String>{};
  DateTime? _due;

  /// «توزيع الأتوبيسات» rather than a plain job.
  bool _bus = false;
  late final Future<List<HubServant>> _servants =
      widget.own ? Future.value(const []) : widget.repo.servants();

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty && (widget.own || _picked.isNotEmpty);

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final d = await pickDate(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (d != null && mounted) setState(() => _due = d);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final note = _note.text.trim();
    final ok = await Ui.runGuarded(
      context,
      () => widget.own
          ? widget.repo.addOwn(eventId: widget.eventId, title: title, due: _due)
          : () async {
              final id = await widget.repo.assign(
                eventId: widget.eventId,
                title: title,
                note: note.isEmpty ? null : note,
                due: _due,
                servantIds: _picked.toList(),
              );
              if (_bus) await widget.repo.setJobKind(id, bus: true);
            }(),
    );
    if (!ok || !mounted) return;
    widget.onDone();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(widget.own ? AppStrings.jobsAddOwn : AppStrings.jobsAdd,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (widget.own)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(AppStrings.jobAddOwnHint,
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('job-title'),
            controller: _title,
            decoration: const InputDecoration(
              labelText: AppStrings.jobTitleLabel,
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          if (!widget.own) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 0,
              children: [
                // «توزيع الأتوبيسات» is a template that also makes it the bus job.
                if (widget.offerBus)
                ChoiceChip(
                  key: const Key('job-bus'),
                  avatar: const Icon(Icons.directions_bus_rounded, size: 16),
                  label: const Text(AppStrings.busesTitle,
                      style: TextStyle(fontSize: 12)),
                  selected: _bus,
                  onSelected: (on) => setState(() {
                    _bus = on;
                    _title.text = on ? AppStrings.busesTitle : '';
                  }),
                ),
                for (final t in AppStrings.jobTemplates)
                  ActionChip(
                    label: Text(t, style: const TextStyle(fontSize: 12)),
                    onPressed: () => setState(() {
                      _bus = false;
                      _title.text = t;
                    }),
                  ),
              ],
            ),
            if (_bus)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(AppStrings.jobTypeBusHint,
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
            const SizedBox(height: 10),
            const Text(AppStrings.jobWho,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            FutureBuilder<List<HubServant>>(
              future: _servants,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Text(AppStrings.loadFailed);
                }
                if (!snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return Wrap(
                  spacing: 6,
                  runSpacing: 0,
                  children: [
                    for (final s in snap.data!)
                      FilterChip(
                        label: Text(s.name),
                        selected: _picked.contains(s.id),
                        onSelected: (on) => setState(() =>
                            on ? _picked.add(s.id) : _picked.remove(s.id)),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: AppStrings.jobNoteLabel,
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDue,
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(
                    _due == null
                        ? AppStrings.jobNoDue
                        : AppDateUtils.formatDate(_due!),
                  ),
                ),
              ),
              if (_due != null)
                IconButton(
                  tooltip: AppStrings.delete,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _due = null),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _valid ? _save : null,
            child: Text(widget.own
                ? AppStrings.jobAddOwnSave
                : AppStrings.jobAssignSave),
          ),
        ],
      ),
    );
  }
}

/// Hands a job to another servant: all of it, or just a helper.
Future<void> showHandOverSheet(
  BuildContext context, {
  required EventResponsibility job,
  required EventHubRepository repo,
  required String myId,
  required VoidCallback onDone,
}) =>
    _showFormSheet(
      context,
      _HandOverSheet(job: job, repo: repo, myId: myId, onDone: onDone),
    );

class _HandOverSheet extends StatefulWidget {
  const _HandOverSheet({
    required this.job,
    required this.repo,
    required this.myId,
    required this.onDone,
  });

  final EventResponsibility job;
  final EventHubRepository repo;
  final String myId;
  final VoidCallback onDone;

  @override
  State<_HandOverSheet> createState() => _HandOverSheetState();
}

class _HandOverSheetState extends State<_HandOverSheet> {
  late final Future<List<HubServant>> _servants = widget.repo.servants();
  String? _to;
  bool _helper = false;

  Future<void> _confirm() async {
    final ok = await Ui.runGuarded(
      context,
      () => widget.repo.handOver(widget.job.id, _to!, asHelper: _helper),
    );
    if (!ok || !mounted) return;
    widget.onDone();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final taken = {
      widget.myId,
      for (final a in widget.job.assignees) a.id,
    };
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          const Text(AppStrings.jobHandOverTitle,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(AppStrings.jobHandOverHint,
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 10),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                  value: false, label: Text(AppStrings.jobHandOverFull)),
              ButtonSegment(
                  value: true, label: Text(AppStrings.jobHandOverHelper)),
            ],
            selected: {_helper},
            onSelectionChanged: (s) => setState(() => _helper = s.first),
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<HubServant>>(
            future: _servants,
            builder: (context, snap) {
              if (snap.hasError) return const Text(AppStrings.loadFailed);
              if (!snap.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Wrap(
                spacing: 6,
                children: [
                  for (final s in snap.data!)
                    if (!taken.contains(s.id))
                      ChoiceChip(
                        label: Text(s.name),
                        selected: _to == s.id,
                        onSelected: (_) => setState(() => _to = s.id),
                      ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _to == null ? null : _confirm,
            child: const Text(AppStrings.jobHandOverConfirm),
          ),
        ],
      ),
    );
  }
}

/// Picks servants: several ([multiple]) or one. [current] starts selected
/// (with one pick it is left out, being who has it now). Null when closed.
Future<List<String>?> pickServants(
  BuildContext context, {
  required String title,
  required String hint,
  required Future<List<HubServant>> servants,
  Set<String> current = const {},
  bool multiple = false,
}) =>
    showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ServantPicker(
        title: title,
        hint: hint,
        servants: servants,
        current: current,
        multiple: multiple,
      ),
    );

class _ServantPicker extends StatefulWidget {
  const _ServantPicker({
    required this.title,
    required this.hint,
    required this.servants,
    required this.current,
    required this.multiple,
  });

  final String title;
  final String hint;
  final Future<List<HubServant>> servants;
  final Set<String> current;
  final bool multiple;

  @override
  State<_ServantPicker> createState() => _ServantPickerState();
}

class _ServantPickerState extends State<_ServantPicker> {
  late final Set<String> _picked =
      widget.multiple ? {...widget.current} : <String>{};

  bool get _changed => widget.multiple
      ? _picked.length != widget.current.length ||
          !_picked.containsAll(widget.current)
      : _picked.isNotEmpty;

  void _toggle(String id) => setState(() {
        if (widget.multiple) {
          if (!_picked.remove(id)) _picked.add(id);
        } else {
          _picked
            ..clear()
            ..add(id);
        }
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Text(widget.title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(widget.hint,
            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 10),
        FutureBuilder<List<HubServant>>(
          future: widget.servants,
          builder: (context, snap) {
            if (snap.hasError) return const Text(AppStrings.loadFailed);
            if (!snap.hasData) {
              return const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return Wrap(
              spacing: 6,
              children: [
                for (final s in snap.data!)
                  if (widget.multiple || !widget.current.contains(s.id))
                    FilterChip(
                      label: Text(s.name),
                      selected: _picked.contains(s.id),
                      onSelected: (_) => _toggle(s.id),
                    ),
              ],
            );
          },
        ),
        if (widget.multiple && _picked.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(AppStrings.jobChangeWhoNone,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger)),
          ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('servant-picker-save'),
          onPressed: _changed
              ? () => Navigator.of(context).pop(_picked.toList())
              : null,
          child: const Text(AppStrings.jobHandOverConfirm),
        ),
      ],
    );
  }
}
