import 'dart:async';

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
/// «مين عليها» is the one way to change who is on it: the admin sets
/// anyone; a servant on it ([myId]) adds helpers or hands it over.
Future<void> showResponsibilitySheet(
  BuildContext context, {
  required EventResponsibility job,
  required EventHubRepository repo,
  required bool canEdit,
  required bool isAdmin,
  required Future<EventResponsibility?> Function() refresh,
  required VoidCallback onChanged,
  String myId = '',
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
        myId: myId,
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
    this.myId = '',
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
  /// The servant looking: on the job, «مين عليها» adds or hands over.
  final String myId;

  @override
  State<_JobSheet> createState() => _JobSheetState();
}

class _JobSheetState extends State<_JobSheet> {
  late EventResponsibility _job = widget.job;
  late final _note = TextEditingController(text: widget.job.note ?? '');
  final _newItem = TextEditingController();

  /// The notes as last sent: only a change is saved.
  late String _sentNote = widget.job.note ?? '';
  Timer? _noteTimer;
  bool _noteSaved = false;

  @override
  void initState() {
    super.initState();
    _note.addListener(_noteTyped);
  }

  /// Notes save by themselves a moment after typing stops.
  void _noteTyped() {
    if (!widget.canEdit || _note.text == _sentNote) return;
    _noteTimer?.cancel();
    _noteTimer = Timer(const Duration(milliseconds: 800), _saveNote);
    if (_noteSaved) setState(() => _noteSaved = false);
  }

  Future<void> _saveNote() async {
    final text = _note.text;
    if (text == _sentNote || !mounted) return;
    final before = _sentNote;
    _sentNote = text;
    final ok =
        await Ui.runGuarded(context, () => widget.repo.saveNote(_job.id, text));
    if (!mounted) return;
    if (!ok) {
      _sentNote = before;
      return;
    }
    widget.onChanged();
    setState(() => _noteSaved = true);
  }

  @override
  void dispose() {
    _noteTimer?.cancel();
    // Closed before the pause was over: the last words still go.
    final text = _note.text;
    if (widget.canEdit && text != _sentNote) {
      unawaited(widget.repo
          .saveNote(_job.id, text)
          .then((_) => widget.onChanged(), onError: (_) {}));
    }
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

  /// «مين عليها»: the admin sets exactly who; a servant on it adds helpers,
  /// and unticking themself as well hands it to the first one added.
  Future<void> _who() async {
    final job = _job;
    final current = {for (final a in job.assignees) a.id};
    final picked = await pickServants(
      context,
      title: AppStrings.jobWho,
      hint: widget.isAdmin ? AppStrings.jobChangeWhoHint : AppStrings.jobWhoHint,
      servants: widget.repo.servants(),
      current: current,
      multiple: true,
    );
    if (picked == null || !mounted) return;
    if (widget.isAdmin) {
      await _change(() => widget.repo.setAssignees(job.id, picked));
      return;
    }
    final added = [
      for (final id in picked)
        if (!current.contains(id)) id
    ];
    final stays = picked.contains(widget.myId);
    final othersOff = current.any((id) => id != widget.myId && !picked.contains(id));
    if (othersOff) {
      Ui.info(context, AppStrings.jobWhoOnlyAdminRemoves);
      return;
    }
    if (!stays && added.isEmpty) {
      Ui.info(context, AppStrings.jobWhoLeaveToSomeone);
      return;
    }
    await _change(() async {
      // Helpers first: once handed over, the job is no longer this
      // servant's to add people to.
      for (final id in stays ? added : added.skip(1)) {
        await widget.repo.handOver(job.id, id, asHelper: true);
      }
      if (!stays) {
        await widget.repo.handOver(job.id, added.first, asHelper: false);
      }
    });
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
          if (widget.isAdmin || widget.canEdit) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('job-who'),
                onPressed: _who,
                icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                label: const Text(AppStrings.jobWho),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (widget.canEdit) _doneSwitch(job) else _stateChip(job),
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
          if (widget.canEdit)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _noteSaved ? AppStrings.saved : AppStrings.jobNotesAutoSave,
                style: TextStyle(
                    fontSize: 11.5,
                    color: _noteSaved ? AppColors.success : AppColors.muted),
              ),
            ),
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

  /// «لسه ما بدأتش» / «شغال عليها» / «تمت», as the list shows it.
  static String _stateText(EventResponsibility job) => job.isDone
      ? AppStrings.jobStateDone
      : job.underWay
          ? AppStrings.jobStateDoing
          : AppStrings.jobStateTodo;

  /// One switch: done or not. «شغال عليها» follows the checklist.
  Widget _doneSwitch(EventResponsibility job) => Material(
        color: job.isDone ? AppColors.successTint : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: SwitchListTile(
          key: const Key('job-done'),
          value: job.isDone,
          onChanged: (on) => _change(() => widget.repo.setState(
              job.id, on ? ResponsibilityState.done : ResponsibilityState.todo)),
          title: const Text(AppStrings.jobDoneSwitch,
              style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(_stateText(job)),
          activeThumbColor: AppColors.success,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );

  Widget _stateChip(EventResponsibility job) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Chip(label: Text(_stateText(job))),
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
}) =>
    _showFormSheet(
      context,
      _AssignSheet(eventId: eventId, repo: repo, onDone: onDone),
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
  });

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
          : widget.repo.assign(
              eventId: widget.eventId,
              title: title,
              note: note.isEmpty ? null : note,
              due: _due,
              servantIds: _picked.toList(),
            ),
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
                for (final t in AppStrings.jobTemplates)
                  ActionChip(
                    label: Text(t, style: const TextStyle(fontSize: 12)),
                    onPressed: () => setState(() => _title.text = t),
                  ),
              ],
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
