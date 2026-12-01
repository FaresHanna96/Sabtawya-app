import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/config/coptic_feasts.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/lesson.dart';
import 'package:sabtawya/features/attendance/break_sheet.dart';
import 'package:sabtawya/features/lessons/lesson_widgets.dart';

BreakChoice? _result;

/// Opens the sheet from a button; what it returns lands in [_result].
Future<void> _open(WidgetTester tester, {LessonBreak? current}) async {
  // The sheet is taller than the default test screen.
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _result = null;
  await tester.pumpWidget(MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => _result = await showBreakSheet(
                context,
                date: DateTime(2026, 12, 5),
                current: current,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

bool _canSave(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _reason(LessonBreakReason r) =>
    find.byKey(ValueKey('breakReason_${r.wire}'));

Future<void> _save(WidgetTester tester) =>
    _tap(tester, find.text(AppStrings.save));

/// A نشاط ترفيهي asks what happens to the lesson and to the attendance: both
/// are answered by the admin, not offered by default.
Future<void> _answerActivity(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('breakPostpone')));
  await _tap(tester, find.byKey(const ValueKey('breakAttendanceNotTaken')));
}

void main() {
  group('the title of a no-lesson day', () {
    LessonBreak day(
      LessonBreakKind kind, [
      LessonBreakReason? reason,
      String? detail,
    ]) =>
        LessonBreak(
          kind: kind,
          shift: false,
          reason: reason,
          reasonDetail: detail,
        );

    test('names the reason after the kind', () {
      expect(
        day(LessonBreakKind.holiday, LessonBreakReason.feast, 'عيد الصليب')
            .title,
        'إجازة: عيد الصليب',
      );
      expect(day(LessonBreakKind.activity, LessonBreakReason.trip).title,
          'نشاط ترفيهي: رحلة');
      expect(day(LessonBreakKind.activity, LessonBreakReason.party).title,
          'نشاط ترفيهي: حفلة');
      expect(day(LessonBreakKind.activity, LessonBreakReason.funDay).title,
          'نشاط ترفيهي: يوم ترفيهي');
      expect(LessonBreakReason.fromWire('fun_day'), LessonBreakReason.funDay);
      expect(
        day(LessonBreakKind.holiday, LessonBreakReason.other, 'امتحانات').title,
        'إجازة: امتحانات',
      );
    });

    test('is only the kind for a day with no reason', () {
      expect(day(LessonBreakKind.holiday).title, 'إجازة');
      expect(day(LessonBreakKind.activity).title, 'نشاط ترفيهي');
    });

    test('an unknown reason from the database is no reason', () {
      expect(LessonBreakReason.fromWire(null), isNull);
      expect(LessonBreakReason.fromWire('picnic'), isNull);
      expect(LessonBreakReason.fromWire('trip'), LessonBreakReason.trip);
    });

    test('the programme hands back everything saved about the day', () {
      const saved = LessonBreak(
        kind: LessonBreakKind.holiday,
        shift: false,
        reason: LessonBreakReason.feast,
        reasonDetail: 'سبت النور',
      );
      const programme = LessonProgramme(
        [],
        {},
        {'2026-12-05': false},
        {'2026-12-05': LessonBreakKind.holiday},
        {},
        {'2026-12-05': saved},
      );
      expect(programme.breakInfoOn(DateTime(2026, 12, 5))?.title,
          'إجازة: سبت النور');
      expect(programme.breakInfoOn(DateTime(2026, 12, 12)), isNull);
    });

    test('عيد offers only the feasts the service stops for', () {
      expect(kCopticFeasts, [
        'ليلة عيد القيامة',
        'عيد الميلاد',
        'ليلة عيد الغطاس',
        'سبت لعازر',
      ]);
      expect(
        kCopticFeasts.every((f) => f.runes.length <= kBreakReasonMaxLength),
        isTrue,
      );
    });
  });

  group('each kind offers its own reasons', () {
    const offered = {
      LessonBreakKind.holiday: [
        LessonBreakReason.feast,
        LessonBreakReason.other,
      ],
      LessonBreakKind.activity: [
        LessonBreakReason.party,
        LessonBreakReason.trip,
        LessonBreakReason.funDay,
        LessonBreakReason.other,
      ],
    };

    for (final entry in offered.entries) {
      testWidgets(entry.key.label, (tester) async {
        await _open(tester);
        await _tap(tester, find.text(entry.key.label));
        for (final reason in LessonBreakReason.values) {
          expect(_reason(reason),
              entry.value.contains(reason) ? findsOneWidget : findsNothing,
              reason: reason.wire);
        }
      });
    }

    for (final reason in [
      LessonBreakReason.party,
      LessonBreakReason.trip,
      LessonBreakReason.funDay,
    ]) {
      testWidgets('${reason.label} needs nothing more', (tester) async {
        await _open(tester);
        await _tap(tester, _reason(reason));
        await _answerActivity(tester);
        await _save(tester);
        expect(_result?.kind, LessonBreakKind.activity);
        expect(_result?.reason, reason);
        expect(_result?.reasonDetail, isNull);
      });
    }

    testWidgets('a reason the new kind does not offer is asked again',
        (tester) async {
      await _open(tester);
      await _tap(tester, _reason(LessonBreakReason.party));
      await _tap(tester, find.text(AppStrings.breakHoliday));
      expect(_canSave(tester), isFalse);
      // «حاجة تانية», which both kinds offer, stays chosen with its words.
      await _tap(tester, _reason(LessonBreakReason.other));
      await tester.enterText(
          find.byKey(const ValueKey('breakReasonText')), 'امتحانات');
      await tester.pump();
      await _tap(tester, find.text(AppStrings.breakActivity));
      await _answerActivity(tester);
      expect(_canSave(tester), isTrue);
    });
  });

  group('a نشاط ترفيهي has no answer until the admin gives one', () {
    testWidgets('the lesson and attendance are asked, none chosen',
        (tester) async {
      await _open(tester);
      await _tap(tester, _reason(LessonBreakReason.trip));
      expect(_canSave(tester), isFalse);
      expect(find.text(AppStrings.breakNeedAnswers), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('breakPostpone')));
      expect(_canSave(tester), isFalse);
      await _tap(tester, find.byKey(const ValueKey('breakAttendanceTaken')));
      expect(_canSave(tester), isTrue);
      expect(find.text(AppStrings.breakNeedAnswers), findsNothing);
      await _save(tester);
      expect(_result?.shift, isTrue);
      expect(_result?.attendanceTaken, isTrue);
    });

    testWidgets('a reason still comes first, then the answers', (tester) async {
      await _open(tester);
      await _tap(tester, _reason(LessonBreakReason.trip));
      await _tap(tester, find.byKey(const ValueKey('breakPostpone')));
      await _tap(tester, find.byKey(const ValueKey('breakAttendanceNotTaken')));
      await _tap(tester, _reason(LessonBreakReason.party));
      expect(_canSave(tester), isTrue);
      await _save(tester);
      expect(_result?.reason, LessonBreakReason.party);
    });

    testWidgets('a saved نشاط ترفيهي keeps its answers', (tester) async {
      await _open(
        tester,
        current: const LessonBreak(
          kind: LessonBreakKind.activity,
          shift: false,
          reason: LessonBreakReason.trip,
        ),
      );
      expect(_canSave(tester), isTrue);
      await _save(tester);
      expect(_result?.shift, isFalse);
      expect(_result?.attendanceTaken, isFalse);
    });

    testWidgets('switching from إجازة asks the answers again', (tester) async {
      await _open(
        tester,
        current: const LessonBreak(
          kind: LessonBreakKind.holiday,
          shift: false,
          reason: LessonBreakReason.other,
          reasonDetail: 'امتحانات',
        ),
      );
      expect(_canSave(tester), isTrue);
      await _tap(tester, find.text(AppStrings.breakActivity));
      expect(_canSave(tester), isFalse);
      await _answerActivity(tester);
      expect(_canSave(tester), isTrue);
    });
  });

  for (final kind in [AppStrings.breakHoliday, AppStrings.breakActivity]) {
    group('saving $kind', () {
      testWidgets('is blocked until a reason is chosen', (tester) async {
        await _open(tester);
        await _tap(tester, find.text(kind));
        expect(_canSave(tester), isFalse);
      });

      testWidgets('حاجة تانية needs words', (tester) async {
        await _open(tester);
        await _tap(tester, find.text(kind));
        await _tap(tester, _reason(LessonBreakReason.other));
        expect(_canSave(tester), isFalse);
        final field = find.byKey(const ValueKey('breakReasonText'));
        await tester.enterText(field, '   ');
        await tester.pump();
        expect(_canSave(tester), isFalse);
        await tester.enterText(field, '  امتحانات  ');
        await tester.pump();
        if (kind == AppStrings.breakActivity) await _answerActivity(tester);
        await _save(tester);
        expect(_result?.reason, LessonBreakReason.other);
        expect(_result?.reasonDetail, 'امتحانات');
      });
    });
  }

  group('عيد', () {
    testWidgets('needs a feast from the list', (tester) async {
      await _open(tester);
      await _tap(tester, find.text(AppStrings.breakHoliday));
      await _tap(tester, _reason(LessonBreakReason.feast));
      expect(_canSave(tester), isFalse);
      for (final feast in kCopticFeasts) {
        expect(find.text(feast), findsOneWidget);
      }
      expect(find.text(AppStrings.breakNeedReason), findsOneWidget);
      await _tap(tester, find.text('عيد الميلاد'));
      expect(find.text(AppStrings.breakNeedReason), findsNothing);
      await _save(tester);
      expect(_result?.reason, LessonBreakReason.feast);
      expect(_result?.reasonDetail, 'عيد الميلاد');
    });
  });

  testWidgets('the typed reason stops at what the database takes',
      (tester) async {
    await _open(tester);
    await _tap(tester, _reason(LessonBreakReason.other));
    final field = find.byKey(const ValueKey('breakReasonText'));
    await tester.enterText(field, 'ا' * kBreakReasonMaxLength);
    await tester.enterText(field, 'ا' * (kBreakReasonMaxLength + 1));
    await tester.pump();
    await _answerActivity(tester);
    await _save(tester);
    expect(_result?.reasonDetail?.runes.length, kBreakReasonMaxLength);
  });

  testWidgets('a sheet cut off below shows a cue until the end is in view',
      (tester) async {
    await _open(tester);
    tester.view.physicalSize = const Size(800, 700);
    await tester.pumpAndSettle();
    final cue = find.byIcon(Icons.keyboard_arrow_down_rounded);
    expect(cue, findsOneWidget);
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(cue, findsNothing);
  });

  testWidgets('typing a reason keeps the cue while more is below',
      (tester) async {
    await _open(tester);
    // Narrow enough that the words scroll inside the box.
    tester.view.physicalSize = const Size(240, 500);
    await tester.pumpAndSettle();
    await _tap(tester, _reason(LessonBreakReason.other));
    await tester.enterText(find.byKey(const ValueKey('breakReasonText')),
        'امتحانات ' * 10);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
  });

  testWidgets('حفظ stays in view on a small phone, with large text',
      (tester) async {
    await _open(tester);
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(AppStrings.save).hitTestable(), findsOneWidget);
  });

  testWidgets('the no-lesson card leads with the reason, on a narrow phone',
      (tester) async {
    tester.view.physicalSize = const Size(280, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const long = 'يوم رياضي مع كنيسة العذراء في النادي';
    await tester.pumpWidget(const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Column(
            children: [
              BreakNotice(LessonBreak(
                kind: LessonBreakKind.activity,
                shift: true,
                reason: LessonBreakReason.other,
                reasonDetail: long,
              )),
              BreakNotice(
                  LessonBreak(kind: LessonBreakKind.holiday, shift: false)),
            ],
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text(long), findsOneWidget);
    expect(find.text('نشاط ترفيهي — الدرس اتأجل للأسبوع اللي بعده'),
        findsOneWidget);
    expect(find.text('إجازة — مفيش درس'), findsOneWidget);
  });

  testWidgets('a long pasted reason is cut, not dropped', (tester) async {
    await _open(tester);
    await _tap(tester, _reason(LessonBreakReason.other));
    final field = find.byKey(const ValueKey('breakReasonText'));
    await tester.enterText(field, 'ب' * (kBreakReasonMaxLength + 5));
    await tester.pump();
    await _answerActivity(tester);
    await _save(tester);
    expect(_result?.reasonDetail, 'ب' * kBreakReasonMaxLength);
  });

  testWidgets('a saved reason is already filled in', (tester) async {
    await _open(
      tester,
      current: const LessonBreak(
        kind: LessonBreakKind.holiday,
        shift: false,
        reason: LessonBreakReason.feast,
        reasonDetail: 'سبت لعازر',
      ),
    );
    expect(find.text('سبت لعازر'), findsOneWidget);
    await _save(tester);
    expect(_result?.reasonDetail, 'سبت لعازر');
  });

  testWidgets('a saved feast that left the list is asked again',
      (tester) async {
    await _open(
      tester,
      current: const LessonBreak(
        kind: LessonBreakKind.holiday,
        shift: false,
        reason: LessonBreakReason.feast,
        reasonDetail: 'عيد مش في القايمة',
      ),
    );
    expect(tester.takeException(), isNull);
    expect(_canSave(tester), isFalse);
  });

  testWidgets('a day saved without a reason asks for one', (tester) async {
    await _open(
      tester,
      current: const LessonBreak(kind: LessonBreakKind.holiday, shift: false),
    );
    expect(_canSave(tester), isFalse);
  });

  testWidgets('a normal day asks no reason', (tester) async {
    await _open(
      tester,
      current: const LessonBreak(kind: LessonBreakKind.holiday, shift: false),
    );
    await _tap(tester, find.text(AppStrings.breakNone));
    expect(find.text(AppStrings.breakReasonTitle), findsNothing);
    await _save(tester);
    expect(_result, isNotNull);
    expect(_result!.kind, isNull);
    expect(_result!.reason, isNull);
  });
}
