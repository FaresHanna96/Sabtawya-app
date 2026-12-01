import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/repositories/lesson_repository.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';
import 'package:sabtawya/features/attendance/break_sheet.dart';

final _year = AttendanceYear(
  id: 'y',
  name: '2026 - 2027',
  startDate: DateTime(2026, 9, 26),
  endDate: DateTime(2027, 6, 26),
  sessionWeekday: 6,
  pointsSundaySchool: 5,
  pointsVespers: 5,
  pointsMass: 5,
  pointsConfession: 5,
  maxPointsPerSession: 20,
  isCurrent: true,
);

AttendanceEntry _entry(String id, {bool mass = false}) => AttendanceEntry.from(
      child: Child(
        id: id,
        classId: 'c',
        fullName: id,
        gender: Gender.boy,
        isActive: true,
      ),
      year: _year,
      record: AttendanceRecord(
        sessionId: 's',
        childId: id,
        sundaySchool: false,
        vespers: false,
        mass: mass,
        confession: false,
        score: 0,
        maxScore: 20,
      ),
    );

/// Opens the sheet from a button and hands back what it returned. With
/// [closes] false the sheet is expected to stay open (save is blocked).
Future<BreakChoice?> _open(
  WidgetTester tester, {
  LessonBreak? current,
  bool hasRecords = false,
  bool closes = true,
  required Future<void> Function() interact,
}) async {
  // The sheet is taller than the default test screen.
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  BreakChoice? result;
  var closed = false;
  await tester.pumpWidget(MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await showBreakSheet(
                  context,
                  date: DateTime(2026, 11, 14),
                  current: current,
                  hasRecords: hasRecords,
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await interact();
  await tester.pumpAndSettle();
  if (closes) expect(closed, isTrue);
  return result;
}

bool _canSave(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

/// Gives the reason a kind of day needs (typed: both kinds offer it).
Future<void> _giveReason(WidgetTester tester) async {
  final other = find.byKey(const ValueKey('breakReason_other'));
  if (other.evaluate().isNotEmpty) {
    await tester.tap(other);
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('breakReasonText')), 'سبب');
    await tester.pump();
  }
}

/// What a نشاط ترفيهي does to the lesson and to the attendance.
Future<void> _answer(
  WidgetTester tester, {
  required bool postpone,
  required bool taken,
}) async {
  await tester.tap(
      find.byKey(ValueKey(postpone ? 'breakPostpone' : 'breakCancel')));
  await tester.pump();
  await tester.tap(find.byKey(
      ValueKey(taken ? 'breakAttendanceTaken' : 'breakAttendanceNotTaken')));
  await tester.pump();
}

/// Gives the reason, then (for a نشاط ترفيهي) the two answers, then saves.
Future<void> _save(
  WidgetTester tester, {
  bool postpone = true,
  bool taken = false,
}) async {
  await _giveReason(tester);
  if (find.byKey(const ValueKey('breakPostpone')).evaluate().isNotEmpty) {
    await _answer(tester, postpone: postpone, taken: taken);
  }
  await tester.tap(find.text(AppStrings.save));
}

void main() {
  group('saving with nobody ticked asks first', () {
    test('nobody present', () {
      expect(nobodyPresent([_entry('a'), _entry('b')]), isTrue);
    });

    test('one present is a normal save', () {
      expect(nobodyPresent([_entry('a'), _entry('b', mass: true)]), isFalse);
    });

    test('an empty class is not asked about', () {
      expect(nobodyPresent(const []), isFalse);
    });
  });

  test('a break from before the kind column reads as a holiday', () {
    expect(LessonBreakKind.fromWire(null), LessonBreakKind.holiday);
    expect(LessonBreakKind.fromWire('activity'), LessonBreakKind.activity);
  });

  group('attendance on a نشاط ترفيهي', () {
    testWidgets('nothing is taken by default: save waits for the answer',
        (tester) async {
      await _open(tester, closes: false, interact: () async {
        expect(find.text(AppStrings.breakAttendanceQuestion), findsOneWidget);
        await _giveReason(tester);
        await tester.tap(find.byKey(const ValueKey('breakPostpone')));
        await tester.pump();
        expect(_canSave(tester), isFalse);
        expect(find.text(AppStrings.breakNeedAnswers), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('breakAttendanceNotTaken')));
        await tester.pump();
        expect(_canSave(tester), isTrue);
      });
    });

    testWidgets('can be taken and counted', (tester) async {
      final c = await _open(tester, interact: () async {
        await _save(tester, taken: true);
      });
      expect(c?.attendanceTaken, isTrue);
    });

    testWidgets('an إجازة never takes attendance', (tester) async {
      final c = await _open(
        tester,
        current: const LessonBreak(
          kind: LessonBreakKind.activity,
          shift: true,
          attendanceTaken: true,
        ),
        interact: () async {
          await tester.tap(find.text(AppStrings.breakHoliday));
          await tester.pump();
          expect(find.text(AppStrings.breakAttendanceQuestion), findsNothing);
          await _save(tester);
        },
      );
      expect(c?.kind, LessonBreakKind.holiday);
      expect(c?.attendanceTaken, isFalse);
    });

    testWidgets('the records warning goes away when the day counts',
        (tester) async {
      await _open(
        tester,
        current: const LessonBreak(
          kind: LessonBreakKind.activity,
          shift: true,
        ),
        hasRecords: true,
        interact: () async {
          expect(find.text(AppStrings.breakHasRecords), findsOneWidget);
          await tester.tap(find.text(AppStrings.breakAttendanceTakenTitle));
          await tester.pump();
          expect(find.text(AppStrings.breakHasRecords), findsNothing);
          await _save(tester, taken: true);
        },
      );
    });

    test('only a counted نشاط ترفيهي stays in the children numbers', () {
      const holiday = LessonBreak(kind: LessonBreakKind.holiday, shift: true);
      const activity = LessonBreak(kind: LessonBreakKind.activity, shift: true);
      const counted = LessonBreak(
        kind: LessonBreakKind.activity,
        shift: true,
        attendanceTaken: true,
      );
      expect(holiday.excludesChildren, isTrue);
      expect(activity.excludesChildren, isTrue);
      expect(counted.excludesChildren, isFalse);
      final map = {'2026-11-14': counted, '2026-11-21': holiday};
      expect(LessonRepository.childrenOff(map, '2026-11-14'), isFalse);
      expect(LessonRepository.childrenOff(map, '2026-11-21'), isTrue);
      expect(LessonRepository.childrenOff(map, '2026-11-28'), isFalse);
    });
  });

  group('the lesson after a break', () {
    testWidgets('is not postponed until the admin says so', (tester) async {
      await _open(tester, closes: false, interact: () async {
        expect(find.text(AppStrings.breakPostponeTitle), findsOneWidget);
        expect(find.text(AppStrings.breakCancelTitle), findsOneWidget);
        await _giveReason(tester);
        await tester.tap(find.byKey(const ValueKey('breakAttendanceNotTaken')));
        await tester.pump();
        expect(_canSave(tester), isFalse);
      });
    });

    testWidgets('can be cancelled instead', (tester) async {
      final c = await _open(tester, interact: () async {
        await _save(tester, postpone: false);
      });
      expect(c?.shift, isFalse);
    });

    testWidgets('can go back to postponing after cancelling', (tester) async {
      final c = await _open(tester, interact: () async {
        await tester.tap(find.text(AppStrings.breakCancelTitle));
        await tester.pump();
        await tester.tap(find.text(AppStrings.breakPostponeTitle));
        await tester.pump();
        await _save(tester);
      });
      expect(c?.shift, isTrue);
    });

    testWidgets('a normal day hides the question', (tester) async {
      final c = await _open(
        tester,
        current:
            const LessonBreak(kind: LessonBreakKind.activity, shift: false),
        interact: () async {
          expect(find.text(AppStrings.breakCancelTitle), findsOneWidget);
          await tester.tap(find.text(AppStrings.breakNone));
          await tester.pump();
          expect(find.text(AppStrings.breakCancelTitle), findsNothing);
          await _save(tester);
        },
      );
      expect(c?.kind, isNull);
    });

    test('the summary names the reason and the outcome', () {
      expect(AppStrings.breakSummary('إجازة', postponed: true),
          contains('اتأجل'));
      expect(AppStrings.breakSummary('نشاط ترفيهي', postponed: false),
          'نشاط ترفيهي — الدرس اتلغى');
    });

    test('a holiday that postpones nothing just says there is no lesson', () {
      expect(AppStrings.breakSummary('إجازة', postponed: false, holiday: true),
          'إجازة — مفيش درس');
      // An older holiday that did postpone still says so (the programme
      // still shifts for it).
      expect(AppStrings.breakSummary('إجازة', postponed: true, holiday: true),
          contains('اتأجل'));
      // An activity keeps its outcome.
      expect(AppStrings.breakSummary('نشاط ترفيهي', postponed: false),
          contains('اتلغى'));
    });
  });

  group('the admin marks a Saturday', () {
    testWidgets('as نشاط ترفيهي, nothing is answered by default',
        (tester) async {
      await _open(tester, closes: false, interact: () async {
        expect(find.text(AppStrings.breakWhatNext), findsOneWidget);
        // A normal day is offered only when the day is already a break.
        expect(find.text(AppStrings.breakNone), findsNothing);
        await _giveReason(tester);
        expect(_canSave(tester), isFalse);
        expect(find.text(AppStrings.breakNeedAnswers), findsOneWidget);
      });
    });

    testWidgets('as نشاط ترفيهי with the answers, the lessons are postponed',
        (tester) async {
      final c = await _open(tester, interact: () async {
        await _save(tester);
      });
      expect(c?.kind, LessonBreakKind.activity);
      expect(c?.shift, isTrue);
      expect(c?.attendanceTaken, isFalse);
    });

    testWidgets('as إجازة: no lesson question, the lessons stay in place',
        (tester) async {
      final c = await _open(tester, interact: () async {
        await tester.tap(find.text(AppStrings.breakHoliday));
        await tester.pump();
        // A holiday is just no lesson that day: nothing to ask.
        expect(find.text(AppStrings.breakWhatNext), findsNothing);
        expect(find.text(AppStrings.breakPostponeTitle), findsNothing);
        expect(find.text(AppStrings.breakCancelTitle), findsNothing);
        await _save(tester);
      });
      expect(c?.kind, LessonBreakKind.holiday);
      expect(c?.shift, isFalse);
    });

    testWidgets('an old إجازة that postponed saves as not postponing',
        (tester) async {
      final c = await _open(
        tester,
        current: const LessonBreak(kind: LessonBreakKind.holiday, shift: true),
        interact: () async {
          expect(find.text(AppStrings.breakWhatNext), findsNothing);
          await _save(tester);
        },
      );
      expect(c?.kind, LessonBreakKind.holiday);
      expect(c?.shift, isFalse);
    });

    testWidgets('an إجازة on a day with records still warns they stop counting',
        (tester) async {
      await _open(
        tester,
        current: const LessonBreak(kind: LessonBreakKind.holiday, shift: false),
        hasRecords: true,
        interact: () async {
          expect(find.text(AppStrings.breakHasRecords), findsOneWidget);
          await _save(tester);
        },
      );
    });

    testWidgets('a نشاط ترفيهي still asks what happens to the lesson',
        (tester) async {
      await _open(tester, interact: () async {
        await tester.tap(find.text(AppStrings.breakActivity));
        await tester.pump();
        expect(find.text(AppStrings.breakWhatNext), findsOneWidget);
        await _save(tester);
      });
    });

    testWidgets('a saved نشاط ترفيهي keeps the answers it was given',
        (tester) async {
      final c = await _open(
        tester,
        current: const LessonBreak(
          kind: LessonBreakKind.activity,
          shift: false,
          reason: LessonBreakReason.trip,
        ),
        interact: () async {
          expect(_canSave(tester), isTrue);
          await tester.tap(find.text(AppStrings.save));
        },
      );
      expect(c?.shift, isFalse);
      expect(c?.attendanceTaken, isFalse);
    });

    testWidgets('back to a normal day', (tester) async {
      final c = await _open(
        tester,
        current: const LessonBreak(
          kind: LessonBreakKind.activity,
          shift: true,
        ),
        hasRecords: true,
        interact: () async {
          expect(find.text(AppStrings.breakHasRecords), findsOneWidget);
          await tester.tap(find.text(AppStrings.breakNone));
          await tester.pump();
          await _save(tester);
        },
      );
      expect(c, isNotNull);
      expect(c!.kind, isNull);
    });
  });
}
