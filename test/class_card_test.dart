import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/class_health.dart';
import 'package:sabtawya/data/models/reports.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/features/classes/classes_screen.dart';
import 'package:sabtawya/features/dashboard/class_health_section.dart';

ClassOverview _class({
  String id = 'c1',
  int boys = 0,
  int girls = 10,
  int servants = 2,
  bool active = true,
}) =>
    ClassOverview(
      classId: id,
      className: '6 بنات',
      sortOrder: 1,
      isActive: active,
      activeChildren: boys + girls,
      boysCount: boys,
      girlsCount: girls,
      servantsCount: servants,
    );

ClassHealth _health(String id, {int servants = 2, int absent = 0}) =>
    ClassHealth(
      classId: id,
      className: id,
      servantsCount: servants,
      activeChildren: 10,
      held: 4,
      taken: 4,
      takenLate: 0,
      prepExpected: 4,
      prepSubmitted: 4,
      prepAccepted: 4,
      absent2plus: absent,
      absentFollowed: 0,
      attendancePct: 80,
    );

ClassWeek _week(String id, {int present = 8, bool recorded = true}) =>
    ClassWeek(
      classId: id,
      present: present,
      children: 10,
      recorded: recorded,
    );

Future<void> _pump(
  WidgetTester tester,
  ClassOverview overview,
  ClassCardFacts facts, {
  VoidCallback? onRecord,
}) =>
    tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SingleChildScrollView(
            // About the width of one class row on a phone.
            child: SizedBox(
              width: 340,
              child: ClassCard(
                overview: overview,
                accent: Colors.blue,
                saturday: DateTime(2026, 11, 21),
                facts: facts,
                onRecord: onRecord ?? () {},
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    ));

void main() {
  group('classCardFacts', () {
    test('joins the week, the health and the prep per class', () {
      final facts = classCardFacts(
        weeks: {'a': _week('a'), 'b': _week('b')},
        health: [_health('a')],
        prepClasses: {'a'},
        noLesson: false,
      );
      expect(facts['a']!.week!.present, 8);
      expect(facts['a']!.score, isNotNull);
      expect(facts['a']!.level, HealthLevel.green);
      expect(facts['a']!.prepSent, isTrue);
      expect(facts['b']!.prepSent, isFalse);
      expect(facts['b']!.score, isNull);
    });

    test('preps not readable: the prep line is unknown', () {
      final facts = classCardFacts(
        weeks: {'a': _week('a')},
        health: const [],
        prepClasses: null,
        noLesson: false,
      );
      expect(facts['a']!.prepSent, isNull);
    });

    test('a Saturday with no lesson expects no prep', () {
      final facts = classCardFacts(
        weeks: {'a': _week('a')},
        health: const [],
        prepClasses: const {},
        noLesson: true,
      );
      expect(facts['a']!.prepSent, isNull);
    });

    test('a class that did not meet has no prep line', () {
      final facts = classCardFacts(
        weeks: const {},
        health: [_health('a')],
        prepClasses: const {},
        noLesson: false,
      );
      expect(facts['a']!.week, isNull);
      expect(facts['a']!.prepSent, isNull);
    });
  });

  test('classCardFacts carries the absences from the health', () {
    final facts = classCardFacts(
      weeks: const {},
      health: [_health('a', absent: 3)],
      prepClasses: null,
      noLesson: false,
    );
    expect(facts['a']!.absent, 3);
  });

  group('ClassCard', () {
    testWidgets('shows the name and the number of children', (tester) async {
      await _pump(tester, _class(boys: 4, girls: 6), const ClassCardFacts());
      expect(find.text('6 بنات'), findsOneWidget);
      expect(find.text('10 ${AppStrings.pillChildren}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no servant: «محتاج خادم»', (tester) async {
      await _pump(tester, _class(servants: 0), const ClassCardFacts());
      expect(find.text(AppStrings.classNeedsServant), findsOneWidget);
    });

    testWidgets('a servant: no «محتاج خادم»', (tester) async {
      await _pump(tester, _class(), const ClassCardFacts());
      expect(find.text(AppStrings.classNeedsServant), findsNothing);
    });

    for (final level in HealthLevel.values) {
      testWidgets('the health ring for $level fits the card', (tester) async {
        await _pump(tester, _class(), ClassCardFacts(score: 38, level: level));
        expect(find.byType(HealthRing), findsOneWidget);
        expect(find.text('38%'), findsOneWidget);
        expect(find.text(ClassHealthSection.labelOf(level)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the ring opens the score, the rest of the card the class',
        (tester) async {
      var score = 0, opened = 0;
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ClassCard(
              overview: _class(),
              accent: Colors.blue,
              saturday: DateTime(2026, 11, 21),
              facts: const ClassCardFacts(score: 60, level: HealthLevel.amber),
              onRecord: () {},
              onTap: () => opened++,
              onHealth: () => score++,
            ),
          ),
        ),
      ));
      await tester.tap(find.byType(HealthRing));
      expect((score, opened), (1, 0));
      await tester.tap(find.text('6 بنات'));
      expect((score, opened), (1, 1));
    });

    testWidgets('the score sheet says what the number is made of',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: ClassHealthDetail(health: _health('a', absent: 2)),
            ),
          ),
        ),
      ));
      expect(find.text(AppStrings.healthFrom), findsOneWidget);
      for (final part in [
        AppStrings.healthPresent,
        AppStrings.healthTaken,
        AppStrings.healthPrep,
        AppStrings.healthFollowUp,
      ]) {
        expect(find.text(part), findsOneWidget);
      }
    });

    testWidgets('absences: «N غايب», none: «✓ تمام», unknown: nothing',
        (tester) async {
      await _pump(tester, _class(), const ClassCardFacts(absent: 2));
      expect(find.text(AppStrings.absentCount(2)), findsOneWidget);
      await _pump(tester, _class(), const ClassCardFacts(absent: 0));
      expect(find.text(AppStrings.allGood), findsOneWidget);
      await _pump(tester, _class(), const ClassCardFacts());
      expect(find.text(AppStrings.allGood), findsNothing);
    });

    testWidgets('«✓ تمام» hides when something else needs a look',
        (tester) async {
      await _pump(
        tester,
        _class(servants: 0),
        const ClassCardFacts(absent: 0),
      );
      expect(find.text(AppStrings.classNeedsServant), findsOneWidget);
      expect(find.text(AppStrings.allGood), findsNothing);
    });

    testWidgets('recorded: no «ما اتسجلش»', (tester) async {
      await _pump(tester, _class(), ClassCardFacts(week: _week('c1')));
      expect(find.text(AppStrings.notRecordedShort), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('not recorded: «ما اتسجلش» opens the attendance',
        (tester) async {
      var recorded = 0;
      await _pump(
        tester,
        _class(),
        ClassCardFacts(week: _week('c1', present: 0, recorded: false)),
        onRecord: () => recorded++,
      );
      await tester.tap(find.text(AppStrings.notRecordedShort));
      expect(recorded, 1);
    });

    testWidgets('an archived class shows no ring and no follow-up',
        (tester) async {
      await _pump(
        tester,
        _class(active: false),
        const ClassCardFacts(score: 40, level: HealthLevel.red, absent: 3),
      );
      expect(find.byType(HealthRing), findsNothing);
      expect(find.text(AppStrings.absentCount(3)), findsNothing);
    });

    testWidgets('large text still fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
        tester,
        _class(servants: 0),
        ClassCardFacts(
          score: 90,
          level: HealthLevel.green,
          absent: 12,
          week: _week('c1', recorded: false),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('AllChildrenRow', () {
    Future<void> pumpRow(WidgetTester tester, int absent, VoidCallback onTap) =>
        tester.pumpWidget(MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: AllChildrenRow(children: 80, absent: absent, onTap: onTap),
            ),
          ),
        ));

    testWidgets('counts everyone and who needs a visit, and opens',
        (tester) async {
      var opened = 0;
      await pumpRow(tester, 9, () => opened++);
      expect(find.text('${AppStrings.allChildren} · 80'), findsOneWidget);
      expect(find.text(AppStrings.needFollowUpCount(9)), findsOneWidget);
      // Not the home's «محتاجين افتقاد», which counts by another rule.
      expect(find.textContaining(AppStrings.attnAbsence), findsNothing);
      await tester.tap(find.byType(AllChildrenRow));
      expect(opened, 1);
    });

    testWidgets('nobody absent: the hint instead', (tester) async {
      await pumpRow(tester, 0, () {});
      expect(find.text(AppStrings.allChildrenHint), findsOneWidget);
    });
  });
}
