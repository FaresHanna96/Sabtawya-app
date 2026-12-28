import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/skeleton.dart';
import '../../data/models/child.dart';
import '../../data/models/profile.dart';
import '../../data/models/reports.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/servant_repository.dart';

/// سجل النشاط: everything the app recorded about who did what, newest first,
/// under the day it happened, more loading on the way down. An admin can
/// narrow it by kind of record, servant, child and period from the bar on top.
/// Admins only (the database refuses everyone else).
class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

/// The periods offered; null means no limit.
enum LogPeriod {
  all(AppStrings.logPeriodAll, null),
  today(AppStrings.logPeriodToday, 0),
  week(AppStrings.logPeriodWeek, 6),
  month(AppStrings.logPeriodMonth, 29);

  const LogPeriod(this.label, this.daysBack);
  final String label;
  final int? daysBack;
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  static const _pageSize = 50;
  static const _repository = ReportRepository();

  /// The record kinds the log holds, in the order they are offered.
  static const _entities = <(String?, String)>[
    (null, AppStrings.logEntityAll),
    ('attendance_records', AppStrings.logEntityAttendance),
    ('children', AppStrings.logEntityChildren),
    ('class_servants', AppStrings.logEntityAssignments),
    ('profiles', AppStrings.logEntityAccounts),
  ];

  final _entries = <ActivityLogEntry>[];
  List<Profile> _servants = const <Profile>[];
  List<Child> _children = const <Child>[];

  Profile? _servant;
  String? _entity;
  Child? _child;
  LogPeriod _period = LogPeriod.all;

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;

  /// The last page failed: wait for the button instead of asking on scroll.
  bool _moreFailed = false;
  String? _error;

  /// Bumped on every new search, so an answer to an old one is ignored.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _search();
    _loadPeople();
  }

  /// The servants and children behind the two pickers; the log works without.
  Future<void> _loadPeople() async {
    try {
      final (servants, children) = await (
        const ServantRepository().servants(),
        const ChildRepository().all(includeInactive: true),
      ).wait;
      if (!mounted) return;
      setState(() {
        _servants = servants;
        _children = children;
      });
    } catch (_) {}
  }

  DateTime? get _from {
    final days = _period.daysBack;
    if (days == null) return null;
    final today = AppDateUtils.dateOnly(DateTime.now());
    return DateTime(today.year, today.month, today.day - days);
  }

  Future<void> _search() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _entries.clear();
      _hasMore = false;
      _moreFailed = false;
    });
    try {
      final page = await _fetch(0);
      if (!mounted || generation != _generation) return;
      setState(() {
        _entries.addAll(page);
        _hasMore = page.length == _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    if (_loadingMore || !_hasMore) return;
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final page = await _fetch(_entries.length);
      if (!mounted || generation != _generation) return;
      setState(() {
        _entries.addAll(page);
        _hasMore = page.length == _pageSize;
      });
    } catch (_) {
      // The rows already shown stay; the button is still there to retry.
      if (generation == _generation) _moreFailed = true;
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<List<ActivityLogEntry>> _fetch(int offset) => _repository.activityPage(
        offset: offset,
        limit: _pageSize,
        actorId: _servant?.id,
        entity: _entity,
        childId: _child?.id,
        from: _from,
      );

  bool get _filtered =>
      _servant != null ||
      _entity != null ||
      _child != null ||
      _period != LogPeriod.all;

  void _clear() {
    setState(() {
      _servant = null;
      _entity = null;
      _child = null;
      _period = LogPeriod.all;
    });
    _search();
  }

  /// Changes a filter and searches again.
  void _filter(VoidCallback change) {
    setState(change);
    _search();
  }

  Future<void> _pickServant() async {
    if (_servants.isEmpty) await _loadPeople();
    if (!mounted) return;
    final picked = await _openSheet<Profile>(NamePickerSheet<Profile>(
      items: _servants,
      nameOf: (s) => s.fullName,
      title: AppStrings.logByServant,
      hint: AppStrings.logSearchServant,
      isSelected: (s) => s.id == _servant?.id,
    ));
    if (picked != null && mounted) _filter(() => _servant = picked);
  }

  Future<void> _pickChild() async {
    if (_children.isEmpty) await _loadPeople();
    if (!mounted) return;
    final picked = await _openSheet<Child>(NamePickerSheet<Child>(
      items: _children,
      nameOf: (c) => c.fullName,
      title: AppStrings.logByChild,
      hint: AppStrings.logSearchChild,
      isSelected: (c) => c.id == _child?.id,
      autofocus: true,
    ));
    if (picked != null && mounted) _filter(() => _child = picked);
  }

  Future<void> _pickEntity() async {
    final i = await _pickOne(
      AppStrings.logByEntity,
      [for (final (_, label) in _entities) label],
      _entities.indexWhere((e) => e.$1 == _entity),
    );
    if (i != null && mounted) _filter(() => _entity = _entities[i].$1);
  }

  Future<void> _pickPeriod() async {
    final i = await _pickOne(
      AppStrings.logByPeriod,
      [for (final p in LogPeriod.values) p.label],
      _period.index,
    );
    if (i != null && mounted) _filter(() => _period = LogPeriod.values[i]);
  }

  /// A short list under its question; answers the place of the one tapped.
  Future<int?> _pickOne(String title, List<String> labels, int current) =>
      _openSheet<int>(SafeArea(
        child: Builder(
          builder: (context) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SheetTitle(title),
                for (final (i, label) in labels.indexed)
                  _PickRow(
                    label: label,
                    selected: i == current,
                    onTap: () => Navigator.of(context).pop(i),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ));

  Future<T?> _openSheet<T>(Widget sheet) => showModalBottomSheet<T>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => sheet,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.activityLogTitle)),
      body: SafeArea(
        child: Column(
          children: [
            _filterBar(),
            Expanded(
              child: _loading
                  ? const SkeletonList()
                  : RefreshIndicator(
                      onRefresh: _search,
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n.metrics.extentAfter < 400 && !_moreFailed) {
                            _more();
                          }
                          return false;
                        },
                        child: _list(),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list() {
    const physics = AlwaysScrollableScrollPhysics();
    const padding = EdgeInsets.fromLTRB(16, 4, 16, 32);
    if (_error != null || _entries.isEmpty) {
      return ListView(
        physics: physics,
        padding: padding,
        children: [
          if (_error != null)
            EmptyState(
              title: AppStrings.loadFailed,
              body: _error,
              icon: Icons.error_outline_rounded,
              action: FilledButton(
                onPressed: _search,
                child: const Text(AppStrings.retry),
              ),
            )
          else
            EmptyState(
              title:
                  _filtered ? AppStrings.logEmptyFiltered : AppStrings.logEmpty,
              icon: Icons.history_rounded,
            ),
        ],
      );
    }

    final days = <List<ActivityLogEntry>>[];
    for (final e in _entries) {
      if (days.isEmpty ||
          !AppDateUtils.isSameDay(days.last.first.createdAt.toLocal(),
              e.createdAt.toLocal())) {
        days.add([]);
      }
      days.last.add(e);
    }
    return ListView.builder(
      physics: physics,
      padding: padding,
      itemCount: days.length + (_hasMore ? 1 : 0),
      itemBuilder: (_, i) => i < days.length
          ? _DayCard(entries: days[i])
          : Padding(
              padding: const EdgeInsets.only(top: 16),
              child: _loadingMore
                  ? const Center(child: CircularProgressIndicator())
                  : OutlinedButton(
                      onPressed: _more,
                      child: const Text(AppStrings.logLoadMore),
                    ),
            ),
    );
  }

  /// Four boxes that stay above the list, each a question and its answer now:
  /// what was changed, by whom, about whom and when.
  Widget _filterBar() {
    final entity = _entities.firstWhere((e) => e.$1 == _entity).$2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _FilterBox(
                  icon: Icons.edit_note_rounded,
                  question: AppStrings.logByEntity,
                  answer: entity,
                  on: _entity != null,
                  onTap: _pickEntity,
                  onClear: () => _filter(() => _entity = null),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FilterBox(
                  icon: Icons.person_outline_rounded,
                  question: AppStrings.logByServant,
                  answer: _servant?.fullName ?? AppStrings.logAnyServant,
                  on: _servant != null,
                  onTap: _pickServant,
                  onClear: () => _filter(() => _servant = null),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _FilterBox(
                  icon: Icons.child_care_rounded,
                  question: AppStrings.logByChild,
                  answer: _child?.fullName ?? AppStrings.logAnyChild,
                  on: _child != null,
                  onTap: _pickChild,
                  onClear: () => _filter(() => _child = null),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FilterBox(
                  icon: Icons.schedule_rounded,
                  question: AppStrings.logByPeriod,
                  answer: _period.label,
                  on: _period != LogPeriod.all,
                  onTap: _pickPeriod,
                  onClear: () => _filter(() => _period = LogPeriod.all),
                ),
              ),
            ],
          ),
          if (_filtered)
            TextButton.icon(
              onPressed: _clear,
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text(AppStrings.logClear),
            ),
        ],
      ),
    );
  }
}

/// One filter: its [question] over the [answer] in force. Green with a ✕ to
/// take it off while it is [on].
class _FilterBox extends StatelessWidget {
  const _FilterBox({
    required this.icon,
    required this.question,
    required this.answer,
    required this.on,
    required this.onTap,
    required this.onClear,
  });

  final IconData icon;
  final String question;
  final String answer;
  final bool on;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: on ? AppColors.oliveTint : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: on ? AppColors.olive : AppColors.navy.withValues(alpha: 0.15),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Row(
            children: [
              const SizedBox(width: 10),
              Icon(icon, size: 20, color: AppColors.navy),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      question,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                    Text(
                      answer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              if (on)
                Tooltip(
                  message: '${AppStrings.logClear}: $question',
                  child: InkWell(
                    onTap: onClear,
                    child: const SizedBox(
                      width: 36,
                      height: 54,
                      child:
                          Icon(Icons.close, size: 18, color: AppColors.muted),
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 6),
                  child: Icon(Icons.expand_more,
                      size: 20, color: AppColors.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A day's records in one card, under the day's name.
class _DayCard extends StatelessWidget {
  const _DayCard({required this.entries});

  final List<ActivityLogEntry> entries;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
          child: Semantics(
            header: true,
            child: Text(
              AppDateUtils.dayLabel(entries.first.createdAt.toLocal()),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ),
        ),
        Card(
          child: Column(
            children: [
              for (final (i, e) in entries.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 60),
                _EntryRow(entry: e),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Who and at what time, then what they did, then the details.
class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final ActivityLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final (icon, kindColor) = switch (entry.entity) {
      'attendance_records' => (Icons.fact_check_rounded, AppColors.success),
      'children' => (Icons.child_care_rounded, AppColors.navy),
      'class_servants' => (Icons.group_add_rounded, AppColors.olive),
      'profiles' => (Icons.person_add_alt_1_rounded, AppColors.sky),
      _ => (Icons.history_rounded, AppColors.muted),
    };
    final deleted = entry.action == 'delete';
    final color = deleted ? AppColors.danger : kindColor;
    final extra = entry.extra;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(deleted ? Icons.delete_outline_rounded : icon,
                size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(entry.who,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        AppDateUtils.formatTime(entry.createdAt),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
                Text(entry.what, style: const TextStyle(fontSize: 13)),
                if (extra != null) ...[
                  const SizedBox(height: 2),
                  Text(extra,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.muted)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The question a sheet answers, the same words as on its box.
class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
        ),
      );
}

/// One choice in a sheet, ticked when it is the current one.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        selected: selected,
        trailing: selected ? const Icon(Icons.check_rounded) : null,
        onTap: onTap,
      );
}

/// A search by name over [items]; tapping one closes the sheet with it.
@visibleForTesting
class NamePickerSheet<T> extends StatefulWidget {
  const NamePickerSheet({
    super.key,
    required this.items,
    required this.nameOf,
    required this.title,
    required this.hint,
    this.isSelected,
    this.autofocus = false,
  });

  final List<T> items;
  final String Function(T item) nameOf;
  final String title;
  final String hint;
  final bool Function(T item)? isSelected;
  final bool autofocus;

  @override
  State<NamePickerSheet<T>> createState() => _NamePickerSheetState<T>();
}

class _NamePickerSheetState<T> extends State<NamePickerSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final nameOf = widget.nameOf;
    final q = ArabicSort.key(_query);
    final shown = [
      for (final item in widget.items)
        if (q.isEmpty || ArabicSort.key(nameOf(item)).contains(q)) item,
    ]..sort((a, b) => ArabicSort.compare(nameOf(a), nameOf(b)));

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            _SheetTitle(widget.title),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                autofocus: widget.autofocus,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text(AppStrings.noResults))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) => _PickRow(
                        label: nameOf(shown[i]),
                        selected: widget.isSelected?.call(shown[i]) ?? false,
                        onTap: () => Navigator.of(context).pop(shown[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
