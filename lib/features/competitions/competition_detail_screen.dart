import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/keyboard_open.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../state/session_controller.dart';
import 'competition_actions.dart';
import 'competition_form_screen.dart';

/// One جزء: its marks, and changing it from ⋮.
class CompetitionDetailScreen extends StatefulWidget {
  const CompetitionDetailScreen({
    super.key,
    required this.competition,
    this.classIds = const {},
  });

  /// The classes chosen on the page before; empty is all of them.
  final Set<String> classIds;

  final Competition competition;

  @override
  State<CompetitionDetailScreen> createState() =>
      _CompetitionDetailScreenState();
}

class _CompetitionDetailScreenState extends State<CompetitionDetailScreen> {
  static const _repository = CompetitionRepository();

  final _sectionKey =
      GlobalKey<AsyncSectionState<List<Map<String, dynamic>>>>();

  // childId -> controller
  final _controllers = <String, TextEditingController>{};

  /// childId -> the mark on the server, as last read or saved from here.
  final _saved = <String, int>{};

  /// How many marks differ from [_saved] right now.
  final _changes = ValueNotifier<int>(0);

  /// As it is after a change from here.
  late Competition _paper = widget.competition;

  String _query = '';

  /// The classes chosen; empty is all of them.
  late Set<String> _classIds = widget.classIds;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _changes.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _repository.childrenWithMarks(_paper.id);
    if (!mounted) return rows;
    for (final row in rows) {
      final id = row['id'] as String;
      final mark = (row['mark'] as num?)?.toInt();
      final text = mark == null ? '' : '$mark';
      final controller = _controllers[id];
      if (controller == null) {
        _controllers[id] = TextEditingController(text: text)
          ..addListener(_count);
        _setSaved(id, mark);
      } else {
        // What was typed here and not saved yet stays.
        final typing = _changed(id);
        _setSaved(id, mark);
        if (!typing && controller.text != text) controller.text = text;
      }
    }
    _count();
    return rows;
  }

  void _setSaved(String id, int? mark) =>
      mark == null ? _saved.remove(id) : _saved[id] = mark;

  bool _changed(String id) =>
      int.tryParse(_controllers[id]!.text.trim()) != _saved[id];

  void _count() => _changes.value = _controllers.keys.where(_changed).length;

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _edit() async {
    if (!Ui.requireOnline(context)) return;
    final edited = await Navigator.of(context).push<Competition>(
      MaterialPageRoute(
        builder: (_) => CompetitionFormScreen(
          yearId: _paper.yearId!,
          stageId: _paper.stageId!,
          paper: _paper,
        ),
      ),
    );
    if (edited != null && mounted) setState(() => _paper = edited);
  }

  Future<void> _shift({required bool later}) async {
    final moved = await shiftPaper(context, _paper, later: later);
    if (moved != null && mounted) setState(() => _paper = moved);
  }

  Future<void> _delete() async {
    final gone = await deletePaper(context, _paper, _saved.length);
    if (gone && mounted) Navigator.of(context).pop();
  }

  /// An old paper outside the competitions can only be deleted, and one with
  /// marks keeps its day. Only the admin deletes marks.
  List<CompetitionMenuItem> _menu({required bool isAdmin}) {
    final staged = _paper.stageId != null;
    final marked = _saved.isNotEmpty;
    return [
      if (staged) (Icons.edit_outlined, AppStrings.edit, _edit),
      if (staged && !marked) ...[
        (
          Icons.event_repeat_rounded,
          AppStrings.postponeWeek,
          () => _shift(later: true),
        ),
        (
          Icons.undo_rounded,
          AppStrings.advanceWeek,
          () => _shift(later: false),
        ),
      ],
      if (isAdmin || (staged && !marked))
        (Icons.delete_outline, AppStrings.delete, _delete),
    ];
  }

  Future<void> _saveAll(List<Map<String, dynamic>> rows) async {
    FocusScope.of(context).unfocus();

    final changed = <String, int>{};
    final removed = <String>{};
    for (final row in rows) {
      final id = row['id'] as String;
      if (!_changed(id)) continue;
      final mark = int.tryParse(_controllers[id]!.text.trim());
      if (mark == null) {
        removed.add(id);
      } else if (mark > _paper.maxMark) {
        Ui.error(
          context,
          AppFailure('${row['full_name']}: ${AppStrings.competitionMaxMark} '
              '${_paper.maxMark}'),
        );
        return;
      } else {
        changed[id] = mark;
      }
    }

    final saved = await Ui.runGuarded(
      context,
      () =>
          _repository.saveMarks(_paper.id, changed: changed, removed: removed),
      successMessage: AppStrings.markSaved,
    );

    if (!saved || !mounted) return;
    _saved
      ..addAll(changed)
      ..removeWhere((id, _) => removed.contains(id));
    _count();
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_paper.title),
        actions: [
          if (session.canManageCompetitions &&
              (session.isAdmin || _paper.stageId != null))
            CompetitionMenu(items: () => _menu(isAdmin: session.isAdmin)),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder<int>(
          valueListenable: _changes,
          builder: (context, changes, child) =>
              UnsavedChangesGuard(dirty: changes > 0, child: child!),
          child: _section(),
        ),
      ),
    );
  }

  Widget _section() {
    return AsyncSection<List<Map<String, dynamic>>>(
      key: _sectionKey,
      load: _load,
      builder: (context, rows, reload) {
        if (rows.isEmpty) {
          return const Center(
            child: EmptyState(
              icon: Icons.groups_outlined,
              title: AppStrings.noChildren,
              body: AppStrings.noChildrenBody,
            ),
          );
        }

        // Group by class, after the search and class filters. Hidden rows keep
        // their typed marks: they live in the controllers, and save covers all.
        final allClassIds = <String>[];
        for (final row in rows) {
          final id = row['class_id'] as String? ?? '';
          if (!allClassIds.contains(id)) allClassIds.add(id);
        }
        final query = _query.trim();
        final byClass = <String, List<Map<String, dynamic>>>{};
        for (final row in rows) {
          final classId = row['class_id'] as String? ?? '';
          if (_classIds.isNotEmpty && !_classIds.contains(classId)) continue;
          if (query.isNotEmpty &&
              !(row['full_name']?.toString() ?? '').contains(query)) {
            continue;
          }
          (byClass[classId] ??= []).add(row);
        }

        final session = context.read<SessionController>();
        String className(String id) {
          for (final c in session.visibleClasses) {
            if (c.classId == id) return c.className;
          }
          return id;
        }

        var rowIndex = 0;
        return Column(
          children: [
            HideWithKeyboard(
                child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  '${AppDateUtils.formatWeekdayMonth(_paper.weekDate)} • '
                  '${AppStrings.competitionOutOf(_paper.maxMark)}',
                  style: const TextStyle(fontSize: 14, color: AppColors.muted),
                ),
              ),
            )),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: AppStrings.search,
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            // Classes as the year x boys/girls grid (no sideways scrolling).
            if (allClassIds.length > 1)
              HideWithKeyboard(
                  child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: ClassFilterChips(
                  classes: [
                    for (final id in allClassIds)
                      ClassFilterOption(id: id, name: className(id)),
                  ],
                  selectedIds: _classIds,
                  onChanged: (ids) => setState(() => _classIds = ids),
                ),
              )),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                children: [
                  if (byClass.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 32),
                      child: Center(
                        child: Text(
                          AppStrings.noResults,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
                  for (final entry in byClass.entries.toList()
                    ..sort((a, b) =>
                        className(a.key).compareTo(className(b.key)))) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, top: 4),
                      child: Text(
                        className(entry.key),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    ...entry.value.map((row) => staggered(
                          rowIndex++,
                          _MarkRow(
                            row: row,
                            maxMark: _paper.maxMark,
                            controller: _controllers[row['id'] as String]!,
                          ),
                        )),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ValueListenableBuilder<int>(
                valueListenable: _changes,
                builder: (context, changes, _) => FilledButton.icon(
                  onPressed: changes == 0 ? null : () => _saveAll(rows),
                  icon: const Icon(Icons.save_outlined),
                  label: Text(changes == 0
                      ? AppStrings.save
                      : '${AppStrings.save} ($changes)'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MarkRow extends StatelessWidget {
  const _MarkRow({
    required this.row,
    required this.maxMark,
    required this.controller,
  });

  final Map<String, dynamic> row;
  final int maxMark;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              row['full_name'] as String? ?? '',
              style: const TextStyle(fontSize: 14),
            ),
          ),
          SizedBox(
            width: 72,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                hintText: '— / $maxMark',
                hintStyle:
                    const TextStyle(fontSize: 12, color: AppColors.muted),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
