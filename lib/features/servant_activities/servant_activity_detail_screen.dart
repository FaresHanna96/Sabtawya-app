import 'package:flutter/material.dart';

import 'prep_review_sheet.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/profile.dart';
import '../../data/models/servant_activity.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../data/repositories/servant_activity_repository.dart';
import '../../state/session_controller.dart';
import 'servant_badges.dart';
import 'servant_follow_widgets.dart';
import 'servant_year.dart';

/// Admin view of one servant's activities: lesson preps + two attendance types.
class ServantActivityDetailScreen extends StatefulWidget {
  const ServantActivityDetailScreen({
    super.key,
    required this.servantId,
    required this.servantName,
  });

  final String servantId;
  final String servantName;

  @override
  State<ServantActivityDetailScreen> createState() =>
      _ServantActivityDetailScreenState();
}

class _ServantActivityDetailScreenState
    extends State<ServantActivityDetailScreen> {
  static const _repo = ServantActivityRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<_DetailData>>();

  /// The data last shown, for the «تقرير الشهر» action.
  _DetailData? _shown;

  /// Whether they serve a class (preps expected) and their mobile; best
  /// effort, the page works without them.
  Future<(bool, String?)> _servantInfo() async {
    try {
      final r = await Future.wait([
        const ClassRepository().classesOfServant(widget.servantId),
        const ServantRepository().servants(),
      ]);
      final classes = r[0] as List;
      final me = (r[1] as List<Profile>)
          .where((p) => p.id == widget.servantId)
          .firstOrNull;
      return (classes.isNotEmpty, me?.mobile);
    } catch (_) {
      return (false, null);
    }
  }

  Future<_DetailData> _load() async {
    final year = context.read<SessionController>().currentYear;
    final yearId = year?.id;
    final info = _servantInfo();
    // This year only: the summary divides by this year's Saturdays.
    Future<List<ServantAttendance>> marks(String type) =>
        _repo.attendancesForServant(
          widget.servantId,
          type,
          from: year?.startDate,
          to: year?.endDate,
        );

    final results = await Future.wait([
      _repo.prepsForServant(widget.servantId),
      marks('sunday_school'),
      marks('servant_meeting'),
      marks('visit'),
      marks('confession'),
      // Preps the admin ticked by hand count like uploaded ones.
      marks('lesson_prep'),
      // One row per Saturday of the year (holidays left out; a نشاط ترفيهي
      // stays): a servant is marked per date, so a class servant and a خادم
      // عام (no class) get the same list.
      yearId == null
          ? Future.value(const <DateTime>[])
          : _repo.sessionDatesForYear(yearId),
      // The نشاط ترفيهي days among them: no prep that day.
      yearId == null
          ? Future.value(const <DateTime>[])
          : _repo
              .activityDatesForYear(yearId)
              .catchError((Object _) => const <DateTime>[]),
    ]);
    return _DetailData(
      preps: results[0] as List<LessonPrep>,
      sundaySchool: results[1] as List<ServantAttendance>,
      servantMeeting: results[2] as List<ServantAttendance>,
      visit: results[3] as List<ServantAttendance>,
      confession: results[4] as List<ServantAttendance>,
      prepMarks: results[5] as List<ServantAttendance>,
      yearDates: results[6] as List<DateTime>,
      activityDays: results[7] as List<DateTime>,
      dates: _heldNewestFirst(results[6] as List<DateTime>),
      isClassServant: (await info).$1,
      mobile: (await info).$2,
    );
  }

  /// Saturdays already held, the latest first.
  static List<DateTime> _heldNewestFirst(List<DateTime> dates) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return [
      for (final d in dates)
        if (!d.isAfter(today)) d,
    ]..sort((a, b) => b.compareTo(a));
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _reviewPrep(LessonPrep prep) async {
    await showPrepReviewSheet(
      context,
      prep: prep,
      onReview: (status, comment) async {
        final ok = await Ui.runGuarded(
          context,
          () => _repo.reviewPrep(
            prepId: prep.id,
            status: status,
            comment: comment,
          ),
          successMessage: AppStrings.reviewedSuccessfully,
        );
        if (ok) await _reload();
      },
    );
  }

  ServantYear _year(_DetailData data) => ServantYear(
        heldSaturdays: data.dates,
        marks: data.marks,
        preps: data.preps,
        today: DateTime.now(),
        classServantIds: {if (data.isClassServant) widget.servantId},
        noPrepDays: data.activityDays,
      );

  void _openReport() {
    final data = _shown;
    if (data == null) return;
    final year = _year(data);
    final now = DateTime.now();
    ServantMonthReport report(DateTime month) {
      final preps = data.preps
          .where((p) =>
              p.sessionDate.year == month.year &&
              p.sessionDate.month == month.month)
          .toList();
      return ServantMonthReport.of(
        year,
        widget.servantId,
        month,
        preps: prepSaturdays(
          preps: preps,
          marks: [
            for (final m in data.prepMarks)
              if (m.date.year == month.year && m.date.month == month.month) m,
          ],
        ),
      );
    }

    showServantReportSheet(
      context,
      servantName: widget.servantName,
      mobile: data.mobile,
      thisMonth: report(DateTime(now.year, now.month)),
      lastMonth: report(DateTime(now.year, now.month - 1)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.servantName)),
      body: SafeArea(
        child: AsyncSection<_DetailData>(
          key: _sectionKey,
          load: _load,
          builder: (context, data, reload) {
            _shown = data;
            // This year only, like the Saturdays they are counted against.
            final year = context.read<SessionController>().currentYear;
            final preps = year == null
                ? data.preps
                : data.preps.where((p) => year.contains(p.sessionDate)).toList();
            // The oldest first: it has waited the longest.
            final waiting = preps.where((p) => p.isPending).toList()
              ..sort((a, b) => a.sessionDate.compareTo(b.sessionDate));
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                if (waiting.isNotEmpty) ...[
                  PrepStrip.waiting(
                    count: waiting.length,
                    onTap: () => _reviewPrep(waiting.first),
                  ),
                  const SizedBox(height: 12),
                ],
                ServantYearCard(
                  sundaySchool: data.sundaySchool.length,
                  servantMeeting: data.servantMeeting.length,
                  visit: data.visit.length,
                  confession: data.confession.length,
                  // Accepted, or ticked by the admin: once per Saturday.
                  preps: prepSaturdays(
                    preps: preps,
                    marks: data.prepMarks,
                    dates: data.yearDates,
                  ),
                  heldSessions: data.dates.length,
                  prepSessions:
                      data.dates.where((d) => !data.isActivityDay(d)).length,
                  onReport: _openReport,
                ),
                const SizedBox(height: 12),
                ServantSaturdaysCard(
                  saturdays: ServantSaturday.listOf(
                    held: data.dates,
                    marks: data.marks,
                    preps: preps,
                    activityDays: data.activityDays,
                  ),
                  onOpenPrep: _reviewPrep,
                ),
                const SizedBox(height: 12),
                ServantBadgeStrip(
                  badges: _year(data).badges(widget.servantId),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _DetailData {
  const _DetailData({
    required this.preps,
    required this.sundaySchool,
    required this.servantMeeting,
    required this.visit,
    required this.confession,
    required this.dates,
    this.prepMarks = const [],
    this.yearDates = const [],
    this.activityDays = const [],
    this.isClassServant = false,
    this.mobile,
  });

  final bool isClassServant;
  final String? mobile;

  final List<LessonPrep> preps;
  final List<ServantAttendance> sundaySchool;
  final List<ServantAttendance> servantMeeting;
  final List<ServantAttendance> visit;
  final List<ServantAttendance> confession;

  /// Preps the admin ticked by hand («تحضير الدرس» marks).
  final List<ServantAttendance> prepMarks;

  /// Every Saturday of the year with a lesson, held or not.
  final List<DateTime> yearDates;

  /// The نشاط ترفيهي Saturdays: servants are marked, there is no prep.
  final List<DateTime> activityDays;

  bool isActivityDay(DateTime d) => activityDays.any((a) => _key(a) == _key(d));

  /// The Saturdays held so far, the latest first (one per date).
  final List<DateTime> dates;

  /// Every mark of the year, the hand-ticked preps included.
  List<ServantAttendance> get marks => [
        ...sundaySchool,
        ...servantMeeting,
        ...visit,
        ...confession,
        ...prepMarks,
      ];

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
