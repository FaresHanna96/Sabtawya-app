import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/class_group_header.dart';
import '../../core/widgets/date_granularity_filter.dart';
import '../../data/models/attendance.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../state/session_controller.dart';
import 'attendance_screen.dart';

/// The Saturdays of the year for one class, earliest first, with what was
/// recorded on each. Tapping a Saturday opens it for editing.
///
/// Saturdays that have not happened yet are hidden by default: the year holds
/// 49 of them. Upcoming dates, when shown, stay chronological so the next
/// Saturday is at the top rather than under months of empty future ones.
class AttendanceHistoryScreen extends StatefulWidget {
  const AttendanceHistoryScreen({super.key, this.initialClassId});

  final String? initialClassId;

  @override
  State<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  static const _repository = AttendanceRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<List<SessionSummary>>>();

  /// The classes chosen; empty is "كل الفصول".
  Set<String> _classIds = <String>{};

  /// When on, Saturdays with no records yet are hidden.
  bool _recordedOnly = false;

  /// When on, the rest of the year's calendar is shown as well.
  bool _showUpcoming = false;

  DateGranularity? _granularity;
  DateTime? _filterFrom;
  DateTime? _filterTo;

  @override
  void initState() {
    super.initState();
    final session = context.read<SessionController>();
    final classes = session.visibleClasses;
    final own = session.myClasses.firstOrNull ?? classes.firstOrNull;
    // An admin opens on "كل الفصول" (empty); a servant on their own class.
    _classIds = widget.initialClassId != null
        ? {widget.initialClassId!}
        : (classes.isEmpty || (session.isAdmin && classes.length > 1))
            ? <String>{}
            : {own!.classId};
  }

  /// The chosen classes (all when none is ticked), one summary per class and
  /// Saturday; [mergeByDate] joins them when several are on screen.
  Future<List<SessionSummary>> _load() async {
    final session = context.read<SessionController>();
    final yearId = session.currentYear?.id;
    if (yearId == null) return <SessionSummary>[];
    final classIds = [
      for (final c in session.visibleClasses)
        if (_classIds.isEmpty || _classIds.contains(c.classId)) c.classId,
    ];
    final lists = await Future.wait([
      for (final id in classIds)
        _repository.sessionSummaries(classId: id, yearId: yearId),
    ]);
    return [for (final l in lists) ...l];
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _open(SessionSummary summary) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AttendanceScreen(
          showAppBar: true,
          // Several classes: the same ones there, «كل الفصول» included.
          initialClassId: summary.classId.isEmpty ? null : summary.classId,
          initialClassIds: summary.classId.isEmpty ? {..._classIds} : null,
          initialDate: summary.sessionDate,
        ),
      ),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final classes = session.visibleClasses;
    final maxPerSession = session.currentYear?.maxPointsPerSession ?? 20;
    final several = _severalClasses(classes);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.attendanceHistory)),
      body: SafeArea(
        child: Column(
          children: [
            _controls(classes),
            Expanded(
              child: AsyncSection<List<SessionSummary>>(
                loading: const SkeletonList(),
                key: _sectionKey,
                load: _load,
                builder: (context, perClass, reload) {
                  final all = several ? mergeByDate(perClass) : perClass;
                  final today = AppDateUtils.dateOnly(DateTime.now());

                  final visible = all.where(
                    (item) {
                      bool passes;
                      if (_showUpcoming && _recordedOnly) {
                        // Union: upcoming unrecorded + all recorded.
                        passes = (item.sessionDate.isAfter(today) &&
                                !item.hasData) ||
                            item.hasData;
                      } else if (_showUpcoming) {
                        passes = item.sessionDate.isAfter(today);
                      } else if (_recordedOnly) {
                        passes = item.hasData;
                      } else {
                        // Default: past + any future that already has data.
                        passes =
                            !item.sessionDate.isAfter(today) || item.hasData;
                      }
                      return passes &&
                          DateGranularityFilter.matchesFilter(
                            date: item.sessionDate,
                            granularity: _granularity,
                            from: _filterFrom,
                            to: _filterTo,
                          );
                    },
                  ).toList()
                    // Oldest Saturday first, the same order as every other
                    // list of Saturdays in the app.
                    ..sort((a, b) => a.sessionDate.compareTo(b.sessionDate));

                  // Dates used as picker options.
                  final allDates = all.map((s) => s.sessionDate).toList()
                    ..sort();

                  final isFiltered = _granularity != null &&
                      (_filterFrom != null || _filterTo != null);

                  // Total score when a filter is active.
                  final totalPoints =
                      isFiltered ? visible.fold(0, (s, r) => s + r.points) : 0;
                  final maxTotalPoints = isFiltered
                      ? visible.fold(
                          0,
                          (s, r) => s + r.activeChildren * maxPerSession,
                        )
                      : 0;

                  return Column(
                    children: [
                      if (allDates.isNotEmpty)
                        DateGranularityFilter(
                          availableDates: allDates,
                          initialGranularity: _granularity,
                          onChanged: (g, from, to) => setState(() {
                            _granularity = g;
                            _filterFrom = from;
                            _filterTo = to;
                          }),
                        ),
                      if (isFiltered)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                          child: Row(
                            children: [
                              Text(
                                AppStrings.pointsInPeriod,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                              const Spacer(),
                              ScoreChip(
                                score: totalPoints,
                                maxScore: maxTotalPoints,
                                compact: true,
                              ),
                            ],
                          ),
                        ),
                      if (visible.isEmpty)
                        Expanded(
                          child: ListView(
                            children: const [
                              SizedBox(height: 40),
                              EmptyState(
                                icon: Icons.event_busy_outlined,
                                title: AppStrings.noSessionsTitle,
                                body: AppStrings.noSessionsBody,
                              ),
                            ],
                          ),
                        )
                      else
                        Expanded(
                          // Several classes are one row per Saturday, so the
                          // list is never split by class.
                          child: ClassGroupedList<SessionSummary>(
                            items: visible,
                            grouped: false,
                            classOf: (s) => s.classId,
                            classOrder: [for (final c in classes) c.classId],
                            classNameOf: (id) =>
                                classes.nameOf(id) ?? '',
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                            itemBuilder: (context, summary, _) => _SummaryTile(
                              summary: summary,
                              maxPerSession: maxPerSession,
                              onTap: () => _open(summary),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// More than one class on screen: "كل الفصول" or several ticked.
  bool _severalClasses(List<ClassOverview> classes) =>
      _classIds.length > 1 || (_classIds.isEmpty && classes.length > 1);


  Widget _controls(List<ClassOverview> classes) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Classes as a one-tap grid (year columns, boys / girls rows)
          // instead of a dropdown.
          if (classes.length > 1)
            ClassFilterChips(
              classes: classes
                  .map((c) =>
                      ClassFilterOption(id: c.classId, name: c.className))
                  .toList(),
              selectedIds: _classIds,
              onChanged: (ids) {
                setState(() => _classIds = ids);
                _reload();
              },
            )
          else if (classes.isNotEmpty)
            Text(
              classes.first.className,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              FilterChip(
                label: const Text(AppStrings.recordedOnly),
                selected: _recordedOnly,
                onSelected: (value) => setState(() => _recordedOnly = value),
              ),
              FilterChip(
                label: const Text(AppStrings.showUpcoming),
                selected: _showUpcoming,
                onSelected: (value) => setState(() => _showUpcoming = value),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------

/// One summary per Saturday, the classes' numbers added up; its class is
/// empty. Locked only when every class is.
@visibleForTesting
List<SessionSummary> mergeByDate(List<SessionSummary> summaries) {
  final byDate = <DateTime, List<SessionSummary>>{};
  for (final s in summaries) {
    (byDate[s.sessionDate] ??= []).add(s);
  }
  return [
    for (final MapEntry(key: date, value: list) in byDate.entries)
      SessionSummary(
        sessionId: '',
        classId: '',
        yearId: list.first.yearId,
        sessionDate: date,
        isLocked: list.every((s) => s.isLocked),
        recordedCount: list.fold(0, (n, s) => n + s.recordedCount),
        presentCount: list.fold(0, (n, s) => n + s.presentCount),
        points: list.fold(0, (n, s) => n + s.points),
        activeChildren: list.fold(0, (n, s) => n + s.activeChildren),
      ),
  ];
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.summary,
    required this.maxPerSession,
    required this.onTap,
  });

  final SessionSummary summary;
  final int maxPerSession;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final maxPoints = summary.activeChildren * maxPerSession;
    final future = summary.sessionDate.isAfter(
      AppDateUtils.dateOnly(DateTime.now()),
    );

    // A past Saturday with nothing recorded is the one that needs doing.
    final missing = !future && !summary.hasData;
    final ratio = summary.activeChildren == 0
        ? 0.0
        : summary.presentCount / summary.activeChildren;
    final statusColor = summary.isLocked
        ? AppColors.muted
        : summary.hasData
            ? AppColors.olive
            : missing
                ? AppColors.warning
                : AppColors.muted;

    return Card(
      margin: EdgeInsets.zero,
      shape: missing
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: AppColors.warning.withValues(alpha: 0.5),
              ),
            )
          : null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  summary.isLocked
                      ? Icons.lock_outline
                      : summary.hasData
                          ? Icons.event_available_rounded
                          : Icons.event_note_outlined,
                  size: 20,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppDateUtils.formatDayDate(summary.sessionDate),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (summary.hasData) ...[
                      Text(
                        '${AppStrings.presentOf} ${summary.presentCount} '
                        '${AppStrings.ofWord} ${summary.activeChildren}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: ratio),
                          duration: const Duration(milliseconds: 700),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => LinearProgressIndicator(
                            value: v,
                            minHeight: 5,
                            backgroundColor:
                                AppColors.navy.withValues(alpha: 0.08),
                            valueColor:
                                const AlwaysStoppedAnimation(AppColors.olive),
                          ),
                        ),
                      ),
                    ] else
                      Text(
                        future
                            ? AppStrings.nextAttendance
                            : AppStrings.notTakenYet,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              missing ? FontWeight.w700 : FontWeight.normal,
                          color: missing ? AppColors.warning : AppColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (summary.hasData)
                ScoreChip(
                  score: summary.points,
                  maxScore: maxPoints,
                  compact: true,
                )
              else
                const Icon(AppIcons.forward, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
