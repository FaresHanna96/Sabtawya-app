import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/features/notifications/notifications_screen.dart';

void main() {
  const kinds = [
    'signup', 'announcement', 'decision', 'prep_submitted', 'prep_reviewed',
    'lesson_changed', 'birthdays', 'child_added', 'attendance_taken',
    'event_added', 'competition_added', 'class_assigned', 'class_activity',
    'permission_view_all_classes', 'permission_attendance_all',
    'permission_competitions', 'permission_events_all',
    'permission_events_create',
    'missing_info', 'absence_followup', 'absence_child', 'class_removed',
    'event_today', 'attendance_missing', 'lesson_prep_reminder', 'app_update',
    'app_update_reminder', 'profile_incomplete', 'first_visit',
    'poll_answer', 'rsvp_answer',
    'resp_assigned', 'resp_changed', 'resp_handover', 'resp_self_added',
    'event_leader', 'prep_assigned', 'event_prep_submitted',
    'event_prep_reviewed', 'event_due', 'event_prep_nudge',
  ];

  test('every kind has its own icon (none shared)', () {
    final icons = [for (final k in kinds) notificationLook(k).$1.codePoint];
    expect(icons.toSet().length, kinds.length);
  });

  test('being added to a class is no longer the lesson-prep book', () {
    expect(notificationLook('class_assigned').$1,
        isNot(notificationLook('prep_submitted').$1));
  });

  test('an unknown kind gets the plain bell', () {
    expect(notificationLook('whatever').$1, notificationLook('also-unknown').$1);
  });
}
