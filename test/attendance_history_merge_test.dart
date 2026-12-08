// سجل الحضور with several classes: one row per Saturday, not one per class.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/features/attendance/attendance_history_screen.dart';

SessionSummary _s(String classId, DateTime date,
        {int present = 0, int active = 10, int points = 0, bool locked = false}) =>
    SessionSummary(
      sessionId: '$classId-$date',
      classId: classId,
      yearId: 'y',
      sessionDate: date,
      isLocked: locked,
      recordedCount: present,
      presentCount: present,
      points: points,
      activeChildren: active,
    );

void main() {
  final sat1 = DateTime(2026, 9, 26);
  final sat2 = DateTime(2026, 10, 3);

  test('each Saturday once, the classes added up, with no class', () {
    final merged = mergeByDate([
      _s('a', sat1, present: 4, active: 10, points: 40),
      _s('b', sat1, present: 7, active: 27, points: 80),
      _s('a', sat2, active: 10),
    ]);
    expect(merged, hasLength(2));
    final first = merged.firstWhere((s) => s.sessionDate == sat1);
    expect(first.classId, isEmpty);
    expect(first.presentCount, 11);
    expect(first.activeChildren, 37);
    expect(first.points, 120);
    expect(first.hasData, isTrue);
    expect(merged.firstWhere((s) => s.sessionDate == sat2).hasData, isFalse);
  });

  test('locked only when every class is', () {
    expect(
      mergeByDate([_s('a', sat1, locked: true), _s('b', sat1)]).single.isLocked,
      isFalse,
    );
    expect(
      mergeByDate([_s('a', sat1, locked: true), _s('b', sat1, locked: true)])
          .single
          .isLocked,
      isTrue,
    );
  });
}
