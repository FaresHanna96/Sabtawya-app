import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/attendance.dart';
import '../../data/models/servant_activity.dart';
import '../../data/repositories/servant_activity_repository.dart';
import '../../data/supabase/db.dart';
import '../../state/session_controller.dart';
import 'lesson_prep_screen.dart';
import 'prep_review_sheet.dart';
import 'servant_follow_widgets.dart';
import 'servant_year.dart';

class MyActivitiesScreen extends StatefulWidget {
  const MyActivitiesScreen({super.key, this.showAppBar = false});

  /// The home shell already has an app bar for this tab; a pushed screen
  /// (from the dashboard) needs its own.
  final bool showAppBar;

  @override
  State<MyActivitiesScreen> createState() => _MyActivitiesScreenState();
}

class _MyActivitiesScreenState extends State<MyActivitiesScreen> {
  static const _repo = ServantActivityRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<_ActivitiesData>>();

  Future<_ActivitiesData> _load() async {
    final session = context.read<SessionController>();
    final classIds = session.myClasses.map((c) => c.classId).toList();
    final year = session.currentYear;
    if (year == null) {
      return const _ActivitiesData(
        sessions: [],
        preps: [],
        marks: [],
        sundaySchool: 0,
        servantMeeting: 0,
        visit: 0,
        confession: 0,
      );
    }

    final (sessions, preps, marks, yearDates, activityDays) =
        await (
      _repo.sessionsForClasses(classIds, yearId: year.id),
      // Status and Saturday only; a prep's page loads its files.
      _repo.myPrepsSummary(),
      // This servant's own marks of this year, in one query: the counts
      // (the percentages divide by this year's Saturdays) and «حضوري».
      _repo.marksForServant(
        servantId: Db.userId!,
        from: year.startDate,
        to: year.endDate,
      ),
      // Every Saturday of the year, for the badges (a general servant has
      // no class sessions of their own); best effort.
      _repo
          .sessionDatesForYear(year.id)
          .catchError((Object _) => const <DateTime>[]),
      // The نشاط ترفيهي days among them: no prep that day.
      _repo
          .activityDatesForYear(year.id)
          .catchError((Object _) => const <DateTime>[]),
    ).wait;
    final counts = ServantActivityRepository.countByType(
      [
        for (final m in marks) {'activity_type': m.activityType}
      ],
    );

    return _ActivitiesData(
      sessions: sessions,
      preps: [
        for (final p in preps)
          if (year.contains(p.sessionDate)) p,
      ],
      marks: marks,
      sundaySchool: counts['sunday_school'] ?? 0,
      servantMeeting: counts['servant_meeting'] ?? 0,
      visit: counts['visit'] ?? 0,
      confession: counts['confession'] ?? 0,
      yearDates: yearDates,
      activityDays: activityDays,
      isClassServant: classIds.isNotEmpty,
    );
  }

  static const _firstShown = 3;
  static const _step = 10;

  /// How many upcoming Saturdays are listed: three, then ten more at every tap
  /// of «عرض المزيد», and «عرض أقل» folds them back once all are shown.
  int _upcomingShown = _firstShown;

  /// The count after one tap: ten more, or back to three when all are shown.
  static int _next(int shown, int total) =>
      shown >= total
          ? _firstShown
          : (shown + _step > total ? total : shown + _step);

  Widget _moreButton(int shown, int total, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        child: Text(
          shown >= total
              ? AppStrings.showLess
              : AppStrings.showMoreCount(total - shown),
        ),
      );

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _open(String sessionId, DateTime date) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            LessonPrepScreen(sessionId: sessionId, sessionDate: date),
      ),
    );
    await _reload();
  }

  Future<void> _openSession(AttendanceSession s) => _open(s.id, s.sessionDate);

  Future<void> _openPrep(LessonPrep p) => _open(p.sessionId, p.sessionDate);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(title: const Text(AppStrings.myActivities))
          : null,
      body: SafeArea(
        child: AsyncSection<_ActivitiesData>(
          key: _sectionKey,
          load: _load,
          builder: (context, data, _) {
            if (data.sessions.isEmpty) {
              return ListView(
                children: [
                  SizedBox(height: MediaQuery.of(context).size.height * 0.06),
                  const EmptyState(
                    icon: Icons.assignment_outlined,
                    title: AppStrings.noLessonPreps,
                    body: AppStrings.noLessonPrepsBody,
                  ),
                ],
              );
            }

            // Only sessions already held count towards the percentage, not
            // the whole year.
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final held = data.sessions
                .where((s) => !s.sessionDate.isAfter(today))
                .toList();

            // The Saturdays the servant's attendance counts: the class's
            // lesson days plus the whole year's (a نشاط ترفيهي has no lesson
            // but is counted), one per date.
            DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
            final heldDays = <DateTime>{
              for (final s in held) dayOf(s.sessionDate),
              for (final d in data.yearDates)
                if (!d.isAfter(today)) dayOf(d),
            }.toList();

            final g = PrepGroups.of(
              data.sessions,
              hasPrep: (id) => data.prepFor(id) != null,
              today: today,
            );
            final current = g.current;
            // This week's prep has its own card on top; one sent early for a
            // later Saturday is a line of the table, not of «باقي السنة».
            final preps = [
              for (final p in data.preps)
                if (p.sessionId != current?.id || !p.sessionDate.isAfter(today))
                  p,
            ];
            final commented = [
              for (final p in data.preps)
                if (p.isCommented && p.sessionId != current?.id) p,
            ]..sort((a, b) => b.sessionDate.compareTo(a.sessionDate));
            final later = [
              for (final s in g.later)
                if (data.prepFor(s.id) == null) s,
            ];
            final laterShown = later.take(_upcomingShown).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                // The one thing to do this week, first.
                if (current != null) ...[
                  FadeSlideIn(
                    child: PrepTodoCard(
                      date: current.sessionDate,
                      prep: data.prepFor(current.id),
                      onOpen: () => _openSession(current),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (commented.isNotEmpty) ...[
                  PrepStrip.commented(
                    count: commented.length,
                    onTap: () => _openPrep(commented.first),
                  ),
                  const SizedBox(height: 12),
                ],
                FadeSlideIn(
                  index: 1,
                  child: ServantYearCard(
                    title: AppStrings.myActivityReport,
                    sundaySchool: data.sundaySchool,
                    servantMeeting: data.servantMeeting,
                    visit: data.visit,
                    confession: data.confession,
                    // Accepted, or ticked by the admin: once per Saturday.
                    preps: prepSaturdays(
                      preps: data.preps,
                      marks: data.marks,
                      dates: [
                        ...data.yearDates,
                        for (final s in data.sessions) s.sessionDate,
                      ],
                    ),
                    heldSessions: heldDays.length,
                    prepSessions: heldDays
                        .where((d) => !data.activityDays.any((a) => dayOf(a) == d))
                        .length,
                  ),
                ),
                const SizedBox(height: 12),
                ServantSaturdaysCard(
                  saturdays: ServantSaturday.listOf(
                    held: heldDays,
                    marks: data.marks,
                    preps: preps,
                    activityDays: data.activityDays,
                    prepDays: [for (final s in g.missed) s.sessionDate],
                  ),
                  onOpenPrep: _openPrep,
                  onUpload: (day) => _openSession(
                    g.missed.firstWhere((s) => dayOf(s.sessionDate) == dayOf(day)),
                  ),
                ),
                const SizedBox(height: 12),
                ServantBadgeStrip(
                  badges: ServantYear(
                    heldSaturdays: [
                      ...data.yearDates,
                      for (final s in held) s.sessionDate,
                    ],
                    marks: data.marks,
                    preps: data.preps,
                    today: DateTime.now(),
                    classServantIds: {
                      if (data.isClassServant && Db.userId != null) Db.userId!,
                    },
                    noPrepDays: data.activityDays,
                  ).badges(Db.userId ?? ''),
                ),
                if (later.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  // Folded: preparing ahead is the exception.
                  SectionCard(
                    title: '${AppStrings.upcomingSaturdays} (${later.length})',
                    collapsible: true,
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      children: [
                        for (final s in laterShown)
                          ListTile(
                            onTap: () => _openSession(s),
                            title: Text(
                              AppDateUtils.formatDayDate(s.sessionDate),
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                            trailing: const Icon(
                              Icons.upload_rounded,
                              color: AppColors.navy,
                              semanticLabel: AppStrings.submitLessonPrep,
                            ),
                          ),
                        if (later.length > _firstShown)
                          _moreButton(
                            laterShown.length,
                            later.length,
                            () => setState(
                              () => _upcomingShown =
                                  _next(laterShown.length, later.length),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ActivitiesData {
  const _ActivitiesData({
    required this.sessions,
    required this.preps,
    required this.marks,
    required this.sundaySchool,
    required this.servantMeeting,
    required this.visit,
    required this.confession,
    this.yearDates = const [],
    this.activityDays = const [],
    this.isClassServant = false,
  });

  /// Every Saturday of the year held or not (no breaks), for the badges.
  final List<DateTime> yearDates;

  /// The نشاط ترفيهي Saturdays: servants are marked, there is no prep.
  final List<DateTime> activityDays;
  final bool isClassServant;

  final List<AttendanceSession> sessions;
  final List<LessonPrep> preps;

  /// This servant's own marks this year.
  final List<ServantAttendance> marks;
  final int sundaySchool;
  final int servantMeeting;
  final int visit;
  final int confession;

  LessonPrep? prepFor(String sessionId) {
    for (final p in preps) {
      if (p.sessionId == sessionId) return p;
    }
    return null;
  }
}

/// A servant's Saturdays in the order «نشاطي» shows them: the next one (to
/// prepare), past ones with no prep sent (a to-do), then the rest of the year.
class PrepGroups {
  const PrepGroups({
    required this.current,
    required this.missed,
    required this.later,
  });

  final AttendanceSession? current;
  final List<AttendanceSession> missed;
  final List<AttendanceSession> later;

  factory PrepGroups.of(
    List<AttendanceSession> sessions, {
    required bool Function(String sessionId) hasPrep,
    required DateTime today,
  }) {
    final day = DateTime(today.year, today.month, today.day);
    final next = sessions.where((s) => !s.sessionDate.isBefore(day)).toList()
      ..sort((a, b) => a.sessionDate.compareTo(b.sessionDate));
    final current = next.isEmpty ? null : next.first;
    final earlier = sessions
        .where((s) => s.sessionDate.isBefore(day) && s.id != current?.id)
        .toList()
      ..sort((a, b) => b.sessionDate.compareTo(a.sessionDate));
    return PrepGroups(
      current: current,
      missed: [
        for (final s in earlier)
          if (!hasPrep(s.id)) s,
      ],
      later: next.length > 1 ? next.sublist(1) : const [],
    );
  }
}

/// The week's to-do: next Saturday's prep, sent or not, with one big button.
@visibleForTesting
class PrepTodoCard extends StatelessWidget {
  const PrepTodoCard({
    super.key,
    required this.date,
    required this.prep,
    required this.onOpen,
  });

  final DateTime date;
  final LessonPrep? prep;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final sent = prep != null;
    final color = sent ? prepStatusColor(prep!.status) : AppColors.coral;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                sent ? prepStatusIcon(prep!.status) : Icons.assignment_late,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      AppStrings.prepTodoTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${AppDateUtils.formatDayDate(date)} · '
                      '${sent ? prepStatusLabel(prep!.status) : AppStrings.prepTodoNotSent}',
                      style: TextStyle(
                          fontSize: 12.5, color: AppColors.readable(color)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          sent
              ? OutlinedButton(
                  onPressed: onOpen,
                  child: Text(
                    prep!.isCommented
                        ? AppStrings.prepResend
                        : AppStrings.lessonPrepTitle,
                  ),
                )
              : FilledButton.icon(
                  onPressed: onOpen,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.upload_rounded),
                  label: const Text(AppStrings.prepTodoUpload),
                ),
        ],
      ),
    );
  }
}
