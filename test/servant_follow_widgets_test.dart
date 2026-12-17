// The admin's page of one servant: the year's numbers, one line per Saturday
// and the badges, each fact once.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/features/servant_activities/servant_follow_widgets.dart';
import 'package:sabtawya/features/servant_activities/servant_year.dart';

Widget _app(Widget child, {double scale = 1}) => MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(320, 800),
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Center(child: SizedBox(width: 288, child: child)),
            ),
          ),
        ),
      ),
    );

LessonPrep _prep(String id, DateTime day, String status) => LessonPrep(
      id: id,
      servantId: 's1',
      servantName: 'مينا',
      sessionId: 'ses-$id',
      sessionDate: day,
      status: status,
      photos: const [],
    );

ServantAttendance _mark(String type, DateTime day) => ServantAttendance(
      id: '$type$day',
      servantId: 's1',
      activityType: type,
      date: day,
      recordedBy: 'a',
    );

final _d5 = DateTime(2026, 12, 5);
final _d12 = DateTime(2026, 12, 12);
final _d19 = DateTime(2026, 12, 19);

void main() {
  group('ServantSaturday.listOf', () {
    test('puts the marks and the prep of a day on one line, latest first', () {
      final list = ServantSaturday.listOf(
        held: [_d5, _d12],
        marks: [_mark('visit', _d5), _mark('sunday_school', _d5)],
        preps: [_prep('p', _d12, 'accepted')],
        activityDays: [_d5],
      );
      expect(list.map((s) => s.date), [_d12, _d5]);
      expect(list.first.prep?.id, 'p');
      expect(list.first.activity, isFalse);
      expect(list.last.marks, {'visit', 'sunday_school'});
      expect(list.last.activity, isTrue);
    });

    test('a prep for a Saturday still to come has its own line on top', () {
      final list = ServantSaturday.listOf(
        held: [_d5, _d12],
        marks: const [],
        preps: [_prep('p', _d19, 'pending')],
      );
      expect(list.map((s) => (s.date, s.held)),
          [(_d19, false), (_d12, true), (_d5, true)]);
    });

    test('of several preps that day, the waiting one shows', () {
      for (final order in [
        ['accepted', 'pending', 'commented'],
        ['pending', 'commented', 'accepted'],
      ]) {
        final list = ServantSaturday.listOf(
          held: [_d5],
          marks: const [],
          preps: [for (final s in order) _prep(s, _d5, s)],
        );
        expect(list.single.prep?.id, 'pending');
      }
    });
  });

  testWidgets('the year card says each number once and sends the report',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(_app(ServantYearCard(
      sundaySchool: 5,
      servantMeeting: 6,
      visit: 0,
      confession: 1,
      preps: 4,
      heldSessions: 11,
      prepSessions: 10,
      onReport: () => opened++,
    )));
    expect(find.text(AppStrings.outOfSaturdays(11)), findsOneWidget);
    expect(find.text('5 من 11'), findsOneWidget);
    expect(find.text('0 من 11'), findsOneWidget);
    // No prep is expected on the نشاط ترفيهي Saturday.
    expect(find.text('4 من 10'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    await tester.tap(find.text(AppStrings.sendMonthReport));
    expect(opened, 1);
  });

  testWidgets('no Saturday held yet does not break the bars', (tester) async {
    await tester.pumpWidget(_app(ServantYearCard(
      sundaySchool: 0,
      servantMeeting: 0,
      visit: 0,
      confession: 1, // marked ahead
      preps: 0,
      heldSessions: 0,
      prepSessions: 0,
      onReport: () {},
    )));
    expect(tester.takeException(), isNull);
  });

  group('the Saturdays card', () {
    final many = [
      for (var i = 0; i < 8; i++)
        ServantSaturday(
            date: DateTime(2026, 12, 12 - 7 * i), marks: const {'visit'}),
    ];

    testWidgets('shows five, the rest on a tap, and folds back',
        (tester) async {
      await tester.pumpWidget(
          _app(ServantSaturdaysCard(saturdays: many, onOpenPrep: (_) {})));
      expect(find.byIcon(AppIcons.visit), findsNWidgets(5));
      await tester.tap(find.text(AppStrings.showMoreCount(3)));
      await tester.pump();
      expect(find.byIcon(AppIcons.visit), findsNWidgets(8));
      await tester.ensureVisible(find.text(AppStrings.showLess));
      await tester.tap(find.text(AppStrings.showLess));
      await tester.pump();
      expect(find.byIcon(AppIcons.visit), findsNWidgets(5));
    });

    testWidgets('opens the prep from its cell; a hand tick only shows',
        (tester) async {
      final handle = tester.ensureSemantics();
      final opened = <String>[];
      await tester.pumpWidget(_app(ServantSaturdaysCard(
        saturdays: [
          ServantSaturday(
              date: _d12,
              marks: const {},
              prep: _prep('p', _d12, 'pending')),
          ServantSaturday(date: _d5, marks: const {'lesson_prep'}),
        ],
        onOpenPrep: (p) => opened.add(p.id),
      )));
      await tester.tap(find.byIcon(Icons.hourglass_top_rounded));
      expect(opened, ['p']);
      expect(
          find.bySemanticsLabel(
              '${AppStrings.lessonPrep}: ${AppStrings.prepPending}'),
          findsOneWidget);
      expect(
          find.bySemanticsLabel(
              RegExp('${AppStrings.chipPrep}: ${AppStrings.markDone}')),
          findsOneWidget);
      handle.dispose();
    });

    testWidgets('a نشاط ترفيهي has no prep mark; a coming Saturday no misses',
        (tester) async {
      await tester.pumpWidget(_app(ServantSaturdaysCard(
        saturdays: [
          ServantSaturday(
              date: _d19,
              marks: const {},
              prep: _prep('p', _d19, 'accepted'),
              held: false),
          ServantSaturday(date: _d5, marks: const {}, activity: true),
        ],
        onOpenPrep: (_) {},
      )));
      expect(find.text(AppStrings.activityDayTag), findsOneWidget);
      expect(find.text(AppStrings.notYet), findsOneWidget);
      // The four activities of the held Saturday only.
      expect(find.byIcon(AppIcons.sundaySchool), findsOneWidget);
      expect(find.byIcon(AppIcons.confession), findsOneWidget);
      // No prep is asked for on either.
      expect(find.byIcon(Icons.assignment_outlined), findsNothing);
    });

    testWidgets('the servant sends a missing prep from its cell; the admin '
        'sees no button', (tester) async {
      final days = ServantSaturday.listOf(
        held: [_d5, _d12],
        // The 5th was ticked by hand: nothing to send.
        marks: [_mark('lesson_prep', _d5)],
        preps: const [],
        prepDays: [_d5, _d12],
      );
      final sent = <DateTime>[];
      await tester.pumpWidget(_app(ServantSaturdaysCard(
          saturdays: days, onOpenPrep: (_) {}, onUpload: sent.add)));
      expect(find.text(AppStrings.missingPrepsHint(1)), findsOneWidget);
      await tester.tap(find.byIcon(Icons.upload_rounded));
      expect(sent, [_d12]);

      await tester.pumpWidget(
          _app(ServantSaturdaysCard(saturdays: days, onOpenPrep: (_) {})));
      expect(find.text(AppStrings.missingPrepsHint(1)), findsNothing);
      expect(find.byIcon(Icons.upload_rounded), findsNothing);
    });

    testWidgets('no Saturday yet says so', (tester) async {
      await tester.pumpWidget(_app(
          ServantSaturdaysCard(saturdays: const [], onOpenPrep: (_) {})));
      expect(find.text(AppStrings.noAttendanceRecords), findsOneWidget);
    });
  });

  testWidgets('a badge says how it is earned on a tap', (tester) async {
    await tester.pumpWidget(_app(const ServantBadgeStrip(badges: [
      ServantBadgeState(ServantBadge.faithful, earned: true, progress: 4),
      ServantBadgeState(ServantBadge.greatPrep, earned: false, progress: 2),
    ])));
    expect(find.text(AppStrings.badgesOf(1, 2)), findsOneWidget);
    expect(find.text(AppStrings.badgeEarnedShort), findsOneWidget);
    expect(find.text(AppStrings.progressOf(2, 5)), findsOneWidget);
    expect(find.text(AppStrings.badgeTapHint), findsOneWidget);
    await tester.tap(find.text(AppStrings.servantBadgeGreatPrep));
    await tester.pump();
    expect(find.textContaining(AppStrings.servantBadgeGreatPrepRule),
        findsOneWidget);
  });

  testWidgets('everything fits 320 px at 1.6× text', (tester) async {
    await tester.pumpWidget(_app(
      Column(children: [
        PrepStrip.waiting(count: 3, onTap: () {}),
        ServantYearCard(
          sundaySchool: 35,
          servantMeeting: 35,
          visit: 0,
          confession: 1,
          preps: 34,
          heldSessions: 36,
          prepSessions: 35,
          onReport: () {},
        ),
        ServantSaturdaysCard(
          saturdays: [
            ServantSaturday(
                date: DateTime(2026, 11, 28),
                marks: const {'visit'},
                activity: true),
          ],
          onOpenPrep: (_) {},
        ),
        ServantBadgeStrip(badges: [
          for (final b in ServantBadge.values)
            ServantBadgeState(b, earned: false),
        ]),
      ]),
      scale: 1.6,
    ));
    expect(tester.takeException(), isNull);
  });
}
