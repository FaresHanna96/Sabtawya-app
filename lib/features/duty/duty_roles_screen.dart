import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/duty.dart';
import '../../data/models/profile.dart';
import '../../data/repositories/duty_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../state/session_controller.dart';

const _duty = DutyRepository();

/// Saves the job, then fills this Saturday so its name shows right away; the
/// later weeks wait for «وزّع السبوت الجاية».
Future<void> saveDutyRole(
  DutyRepository repo, {
  String? id,
  required String name,
  String? classId,
  required List<String> servantIds,
}) async {
  await repo.saveRole(
      id: id, name: name, classId: classId, servantIds: servantIds);
  try {
    await repo.fill(weeks: 1);
  } catch (_) {
    // The job is saved; failing here would make a retry add it twice.
    // «وزّع السبوت الجاية» is still there.
  }
}

/// The admin's list of jobs.
class DutyRolesScreen extends StatefulWidget {
  const DutyRolesScreen({super.key});

  @override
  State<DutyRolesScreen> createState() => _DutyRolesScreenState();
}

class _DutyRolesScreenState extends State<DutyRolesScreen> {
  final _section = GlobalKey<AsyncSectionState<_Jobs>>();

  Future<_Jobs> _load() async {
    final (roles, servants) = await (
      _duty.roles(),
      const ServantRepository().servants(includeInactive: false),
    ).wait;
    return _Jobs(roles, servants);
  }

  Future<void> _open(List<Profile> servants, DutyRole? role) async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => DutyRoleScreen(role: role, servants: servants),
    ));
    await _section.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.dutyJobs)),
      body: AsyncSection<_Jobs>(
        key: _section,
        load: _load,
        builder: (context, data, _) {
          final names = {for (final s in data.servants) s.id: s.fullName};
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              for (final role in data.roles)
                Card(
                  child: ListTile(
                    title: Text(role.name),
                    subtitle: Text(
                      [
                        for (final id in role.servantIds)
                          if (names[id] != null) names[id]!,
                      ].join(' • ').ifEmpty(AppStrings.dutyNoMembers),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(AppIcons.forward),
                    onTap: () => _open(data.servants, role),
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _open(data.servants, null),
                icon: const Icon(Icons.add),
                label: const Text(AppStrings.dutyAddJob),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Jobs {
  const _Jobs(this.roles, this.servants);
  final List<DutyRole> roles;
  final List<Profile> servants;
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// One job: its name, who it is for, and its servants in turn order.
class DutyRoleScreen extends StatefulWidget {
  const DutyRoleScreen({super.key, this.role, required this.servants});

  /// Null to add a job.
  final DutyRole? role;
  final List<Profile> servants;

  @override
  State<DutyRoleScreen> createState() => _DutyRoleScreenState();
}

class _DutyRoleScreenState extends State<DutyRoleScreen> {
  late final _name = TextEditingController(text: widget.role?.name);
  late String? _classId = widget.role?.classId;
  late bool _oneClass = _classId != null;
  late final Map<String, String> _names = {
    for (final s in widget.servants) s.id: s.fullName,
  };
  // Someone who left drops off at the next save.
  late final List<String> _members = [
    for (final id in widget.role?.servantIds ?? const <String>[])
      if (_names.containsKey(id)) id,
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      Ui.info(context, AppStrings.dutyNameRequired);
      return;
    }
    if (_oneClass && _classId == null) {
      Ui.info(context, AppStrings.dutyPickClass);
      return;
    }
    if (!Ui.requireOnline(context)) return;
    final done = await Ui.runGuarded(
      context,
      () => saveDutyRole(
        _duty,
        id: widget.role?.id,
        name: _name.text.trim(),
        classId: _oneClass ? _classId : null,
        servantIds: _members,
      ),
      successMessage: AppStrings.saved,
    );
    if (done && mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final sure = await Ui.confirm(
      context,
      title: AppStrings.dutyDeleteJob,
      message: AppStrings.dutyDeleteJobBody,
      confirmLabel: AppStrings.delete,
      destructive: true,
    );
    if (!sure || !mounted || !Ui.requireOnline(context)) return;
    final done = await Ui.runGuarded(
        context, () => _duty.deleteRole(widget.role!.id));
    if (done && mounted) Navigator.of(context).pop();
  }

  Future<void> _addServant() async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DutyServantPicker(servants: [
        for (final s in widget.servants)
          if (!_members.contains(s.id)) s,
      ]),
    );
    if (picked != null && mounted) setState(() => _members.addAll(picked));
  }

  @override
  Widget build(BuildContext context) {
    final classes = context.watch<SessionController>().visibleClasses;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.role?.name ?? AppStrings.dutyAddJob),
        actions: [
          if (widget.role != null)
            IconButton(
              tooltip: AppStrings.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          TextField(
            controller: _name,
            decoration:
                const InputDecoration(labelText: AppStrings.dutyJobName),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text(AppStrings.dutyWholeService),
                selected: !_oneClass,
                onSelected: (_) => setState(() => _oneClass = false),
              ),
              ChoiceChip(
                label: const Text(AppStrings.dutyOneClass),
                selected: _oneClass,
                onSelected: (_) => setState(() => _oneClass = true),
              ),
            ],
          ),
          if (_oneClass) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue:
                  classes.any((c) => c.classId == _classId) ? _classId : null,
              decoration:
                  const InputDecoration(labelText: AppStrings.dutyPickClass),
              items: [
                for (final c in classes)
                  DropdownMenuItem(value: c.classId, child: Text(c.className)),
              ],
              onChanged: (v) => setState(() => _classId = v),
            ),
          ],
          const SizedBox(height: 16),
          SectionCard(
            title: AppStrings.dutyMembers,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  onReorderItem: (from, to) => setState(() {
                    _members.insert(to, _members.removeAt(from));
                  }),
                  children: [
                    for (var i = 0; i < _members.length; i++)
                      ListTile(
                        key: ValueKey(_members[i]),
                        contentPadding: EdgeInsets.zero,
                        leading: ReorderableDragStartListener(
                          index: i,
                          child: const Icon(Icons.drag_handle,
                              color: AppColors.muted),
                        ),
                        title: Text('${i + 1}. ${_names[_members[i]]}'),
                        trailing: IconButton(
                          tooltip: AppStrings.delete,
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              setState(() => _members.removeAt(i)),
                        ),
                      ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: _addServant,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text(AppStrings.dutyAddServant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text(AppStrings.save)),
        ],
      ),
    );
  }
}

/// Tick several servants at once; they join in the order they were ticked.
class DutyServantPicker extends StatefulWidget {
  const DutyServantPicker({super.key, required this.servants});

  final List<Profile> servants;

  @override
  State<DutyServantPicker> createState() => _DutyServantPickerState();
}

class _DutyServantPickerState extends State<DutyServantPicker> {
  final _picked = <String>[];
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final query = ArabicSort.key(_query);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: AppStrings.dutySearchServant,
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in widget.servants)
                      if (ArabicSort.key(s.fullName).contains(query))
                        CheckboxListTile(
                          key: ValueKey(s.id),
                          title: Text(s.fullName),
                          value: _picked.contains(s.id),
                          onChanged: (on) => setState(() => on == true
                              ? _picked.add(s.id)
                              : _picked.remove(s.id)),
                        ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _picked.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(_picked),
                    child: Text(AppStrings.dutyAddPicked(_picked.length)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
