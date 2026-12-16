import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/app_notification.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/models/lesson.dart';
import '../../data/models/servant_activity.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/repositories/event_repository.dart';
import '../../data/repositories/lesson_repository.dart';
import '../../data/repositories/servant_activity_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../state/session_controller.dart';
import '../announcements/announcement_dialog.dart';
import '../announcements/announcement_poll_view.dart';
import '../announcements/announcements_screen.dart';
import '../attendance/attendance_screen.dart';
import '../children/absence_followup_screen.dart';
import '../children/birthday_screen.dart';
import '../children/child_profile_screen.dart';
import '../classes/class_detail_screen.dart';
import '../classes/classes_screen.dart';
import '../competitions/competition_detail_screen.dart';
import '../competitions/competitions_screen.dart';
import '../duty/duty_screen.dart';
import '../events/event_detail_screen.dart';
import '../events/events_screen.dart';
import '../home/update_check.dart';
import '../lessons/lesson_schedule_screen.dart';
import '../profile/my_profile_screen.dart';
import '../servant_activities/admin_servant_activities_screen.dart';
import '../servant_activities/lesson_prep_screen.dart';
import '../servant_activities/my_activities_screen.dart';
import '../servant_activities/prep_review_sheet.dart';
import '../servant_activities/servant_activity_detail_screen.dart';
import '../servants/pending_requests_screen.dart';
import '../tayio_fairs/fairs_screen.dart';

/// What opening a notification does. The bell and a tapped push share it.
sealed class NotificationTarget {
  const NotificationTarget();
}

/// A page about the thing the notification names.
class OpenScreen extends NotificationTarget {
  const OpenScreen(this.screen);
  final Widget screen;
}

/// Nothing to open (or no longer allowed to): the whole text in a dialog.
class ShowText extends NotificationTarget {
  const ShowText();
}

/// A preparation waiting for the admin's review.
class ReviewPrep extends NotificationTarget {
  const ReviewPrep(this.prep);
  final LessonPrep prep;
}

/// "A new version is out": check for it now.
class CheckForUpdate extends NotificationTarget {
  const CheckForUpdate();
}

/// Who is looking, as far as routing cares.
class NotificationViewer {
  const NotificationViewer({
    this.isAdmin = false,
    this.isGeneralServant = false,
    this.canManageCompetitions = false,
    this.year,
  });

  final bool isAdmin;
  final bool isGeneralServant;

  /// A خادم given «المسابقة».
  final bool canManageCompetitions;
  final AttendanceYear? year;
}

/// The reads routing needs. Each answers null when the thing is gone, not
/// visible to this person, or there is no connection.
class NotificationLookups {
  const NotificationLookups();

  Future<T?> _safe<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } catch (_) {
      return null;
    }
  }

  Future<LessonPrep?> prep(String id) =>
      _safe(() => const ServantActivityRepository().prepById(id));

  Future<Event?> event(String id) => _safe(() async {
        final all = await const EventRepository().listEvents();
        return all.where((e) => e.id == id).firstOrNull;
      });

  Future<Competition?> competition(String id) => _safe(() async {
        final all = await const CompetitionRepository().listCompetitions();
        return all.where((c) => c.id == id).firstOrNull;
      });

  Future<String?> servantName(String id) => _safe(() async {
        final all = await const ServantRepository().servants();
        return all.where((s) => s.id == id).firstOrNull?.fullName;
      });

  /// The class's attendance session on [day], where its preparation goes.
  Future<AttendanceSession?> session(String classId, DateTime day) =>
      _safe(() async {
        final all = await const ServantActivityRepository()
            .sessionsForClasses([classId]);
        return all
            .where((s) => DateUtils.isSameDay(s.sessionDate, day))
            .firstOrNull;
      });

  /// The Saturday of [year] on which the lesson [lessonId] is taught.
  Future<DateTime?> lessonDay(String lessonId, AttendanceYear year) =>
      _safe(() async {
        const repository = LessonRepository();
        final slot = await repository.slotOfLesson(lessonId);
        if (slot == null) return null;
        return dayOfSlot(await repository.programme(), year, slot);
      });
}

/// The first session day of [year] whose lesson is [slot], or null.
DateTime? dayOfSlot(
  LessonProgramme programme,
  AttendanceYear year,
  LessonSlot slot,
) {
  final first =
      LessonProgramme.programmeStart(year.startDate, year.sessionWeekday);
  for (var day = first;
      !day.isAfter(year.endDate);
      day = DateTime(day.year, day.month, day.day + 7)) {
    if (programme.slotOn(day, first) == slot) return day;
  }
  return null;
}

/// The tab of an activity's page a hub notification is about (null for any
/// other kind).
EventHubTab? eventHubTabForKind(String kind) => switch (kind) {
      'resp_assigned' ||
      'resp_changed' ||
      'resp_handover' ||
      'resp_self_added' ||
      'event_due' =>
        EventHubTab.responsibilities,
      'prep_assigned' ||
      'event_prep_submitted' ||
      'event_prep_reviewed' ||
      'event_prep_nudge' =>
        EventHubTab.preps,
      'event_leader' || 'event_tomorrow' => EventHubTab.overview,
      _ => null,
    };

/// Where [n] leads for [viewer].
Future<NotificationTarget> notificationTarget(
  AppNotification n, {
  required NotificationViewer viewer,
  NotificationLookups lookups = const NotificationLookups(),
}) async {
  final ref = n.refId;
  final seesCompetitions =
      viewer.isAdmin || viewer.isGeneralServant || viewer.canManageCompetitions;
  final sent = AppDateUtils.dateOnly(n.createdAt);

  NotificationTarget open(Widget screen) => OpenScreen(screen);

  switch (n.kind) {
    case 'signup':
      return viewer.isAdmin
          ? open(PendingRequestsScreen(highlightId: ref))
          : const ShowText();
    case 'decision' || 'profile_incomplete':
      return open(const MyProfileScreen());
    case 'duty_reminder':
      return open(const DutyScreen());
    case 'birthdays':
      return open(const BirthdayScreen(allClasses: true));
    case 'missing_info':
      return open(AbsenceFollowUpScreen(
          initialClassIds: ref == null ? const {} : {ref},
          allClasses: ref == null,
          initialKind: FollowKind.missing));
    case 'absence_followup':
      return open(AbsenceFollowUpScreen(
          initialClassIds: ref == null ? const {} : {ref},
          allClasses: ref == null,
          openOnAbsent: ref != null,
          initialKind: FollowKind.absent));
    case 'absence_child' || 'first_visit' when n.childId != null:
      return open(ChildProfileScreen(childId: n.childId!));
    case 'child_added' when ref != null:
      return open(ChildProfileScreen(childId: ref));
    // About one child (edited, stopped, moved in, a visit): their profile.
    // Older entries carry only the class.
    case 'class_activity' when n.childId != null:
      return open(ChildProfileScreen(childId: n.childId!));
    case 'class_assigned' || 'class_activity' when ref != null:
      return open(ClassDetailScreen(classId: ref));
    // A new extra permission: the page it opens up.
    case 'permission_view_all_classes':
      return open(const ClassesScreen(showAppBar: true));
    case 'permission_attendance_all':
      return open(const AttendanceScreen(showAppBar: true));
    case 'permission_competitions' when seesCompetitions:
      return open(const CompetitionsScreen());
    case 'permission_events_all' || 'permission_events_create':
      return open(const EventsScreen());
    case 'permission_tayio_fairs':
      return open(const FairsScreen());
    case 'permission_birthdays_all':
      return open(const BirthdayScreen(allClasses: true));
    // That class's sheet for the Saturday the entry names.
    case 'attendance_taken' when ref != null:
      return open(AttendanceScreen(
        showAppBar: true,
        initialClassId: ref,
        initialDate: n.mentionedDate,
      ));
    // The reminder is about the day it was sent.
    case 'attendance_missing' when ref != null:
      return open(AttendanceScreen(
        showAppBar: true,
        initialClassId: ref,
        initialDate: n.createdAt,
      ));
    // Sent on Friday about tomorrow's lesson of that class.
    case 'lesson_prep_reminder':
      final saturday = DateTime(sent.year, sent.month, sent.day + 1);
      final session = ref == null ? null : await lookups.session(ref, saturday);
      return open(session == null
          ? const MyActivitiesScreen(showAppBar: true)
          : LessonPrepScreen(
              sessionId: session.id,
              sessionDate: session.sessionDate,
            ));
    case 'lesson_changed':
      final year = viewer.year;
      var day = ref == null || year == null
          ? null
          : await lookups.lessonDay(ref, year);
      day ??= n.mentionedDate;
      // The Friday notice names no date: it is about the next day.
      if (day == null && n.title.contains('بكرة')) {
        day = DateTime(sent.year, sent.month, sent.day + 1);
      }
      return open(LessonScheduleScreen(focusDate: day));
    // A prep sent for review opens its review sheet. Entries made before the
    // id was kept carry a servant's id, or none.
    case 'prep_submitted':
      final prep = ref == null ? null : await lookups.prep(ref);
      if (prep != null) return ReviewPrep(prep);
      final name = ref == null ? null : await lookups.servantName(ref);
      return open(name == null
          ? const AdminServantActivitiesScreen()
          : ServantActivityDetailScreen(servantId: ref!, servantName: name));
    case 'prep_reviewed':
      final prep = ref == null ? null : await lookups.prep(ref);
      return open(prep == null
          ? const MyActivitiesScreen(showAppBar: true)
          : LessonPrepScreen(
              sessionId: prep.sessionId,
              sessionDate: prep.sessionDate,
            ));
    // Answers to the admin's question: that announcement, on «الردود».
    case 'poll_answer' when viewer.isAdmin && ref != null:
      return open(AnnouncementsScreen(openId: ref));
    case 'event_added' || 'event_today' || 'event_rsvp' || 'rsvp_answer':
      final event = ref == null ? null : await lookups.event(ref);
      return open(event == null
          ? const EventsScreen()
          : EventDetailScreen(event: event));
    case _ when eventHubTabForKind(n.kind) != null:
      final event = ref == null ? null : await lookups.event(ref);
      return open(event == null
          ? const EventsScreen()
          : EventDetailScreen(
              event: event, initialTab: eventHubTabForKind(n.kind)!));
    // Old entries a plain servant may still hold have nothing to open.
    case 'competition_added' when seesCompetitions:
      final competition = ref == null ? null : await lookups.competition(ref);
      return open(competition == null
          ? const CompetitionsScreen()
          : CompetitionDetailScreen(competition: competition));
    case 'app_update' || 'app_update_reminder':
      return const CheckForUpdate();
    // Announcements, being removed from a class, and anything unknown.
    default:
      return const ShowText();
  }
}

/// Opens what [n] is about. Returns once the page or dialog is closed.
Future<void> openNotification(
  BuildContext context,
  AppNotification n, {
  NotificationLookups lookups = const NotificationLookups(),
}) async {
  final session = context.read<SessionController>();
  // The new permission counts at once, not from the next opening of the app.
  if (n.kind.startsWith('permission_')) {
    await session.refreshAll();
    if (!context.mounted) return;
  }
  final target = await notificationTarget(
    n,
    viewer: NotificationViewer(
      isAdmin: session.isAdmin,
      isGeneralServant: session.isGeneralServant,
      canManageCompetitions: session.canManageCompetitions,
      year: session.currentYear,
    ),
    lookups: lookups,
  );
  if (!context.mounted) return;
  switch (target) {
    case OpenScreen(:final screen):
      await Navigator.of(context)
          .push<void>(MaterialPageRoute<void>(builder: (_) => screen));
    case ReviewPrep(:final prep):
      await showPrepReviewSheet(
        context,
        prep: prep,
        onReview: (status, comment) => const ServantActivityRepository()
            .reviewPrep(prepId: prep.id, status: status, comment: comment),
      );
    case CheckForUpdate():
      await checkForUpdatesNow(
        context,
        // The home shell shows the banner (or the forced screen), so go back
        // to it.
        onFound: (update) {
          UpdateService.found.value = update;
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
      );
    case ShowText():
      // A reminder to answer opens the same question.
      final announcement =
          n.kind == 'announcement' || n.kind == 'poll_reminder';
      final ref = n.refId;
      await showAnnouncementDialog(
        context,
        title: n.title,
        body: n.body,
        sentAt: n.createdAt,
        icon:
            announcement ? Icons.campaign_rounded : Icons.notifications_rounded,
        iconColor: announcement ? AppColors.maroon : AppColors.navy,
        showLabel: announcement,
        extra:
            announcement && ref != null ? AnnouncementPollView.of(ref) : null,
      );
  }
}
