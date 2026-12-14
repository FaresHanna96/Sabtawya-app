import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/features/servant_activities/servant_day_widgets.dart';

LessonPrep _prep(String servantId, String status) => LessonPrep.fromMap({
      'id': 'p-$servantId',
      'servant_id': servantId,
      'session_id': 's',
      'status': status,
      'attendance_sessions': {'session_date': '2026-11-21'},
    });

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
            body: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      ),
    );

ServantSlot _slot(String label, {bool on = false, VoidCallback? onTap}) =>
    ServantSlot(
      label: label,
      icon: Icons.circle_outlined,
      color: AppColors.success,
      on: on,
      onTap: onTap ?? () {},
    );

void main() {
  testWidgets('a slot looks pressable and keeps its icon when given',
      (tester) async {
    for (final on in [false, true]) {
      await tester.pumpWidget(_app(ServantSlot(
        label: 'خدمة',
        icon: Icons.star,
        color: AppColors.success,
        on: on,
        onTap: () {},
      )));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.star), findsOneWidget);
      final circle = tester
          .widget<AnimatedContainer>(find.byType(AnimatedContainer))
          .decoration! as BoxDecoration;
      expect(circle.boxShadow, isNotEmpty);
      expect(circle.color, on ? isNot(AppColors.card) : AppColors.card);
    }
  });

  group('ServantDayProgress', () {
    test('only «خدمة» counts: not تحضير, اجتماع, افتقاد or اعتراف', () {
      final marks = {
        'a': {'visit'},
        'b': <String>{},
        'c': {'sunday_school', 'confession'},
      };
      final p = ServantDayProgress.of(
        servantIds: ['a', 'b', 'c'],
        isMarked: (id, type) => marks[id]!.contains(type),
        preps: [_prep('a', 'pending'), _prep('c', 'accepted')],
      );
      expect(p.marked, 1);
      expect(p.total, 3);
      expect(p.pendingPreps, 1);
      expect(p.share, closeTo(1 / 3, 0.001));
    });

    test('a manual prep alone is not attendance', () {
      final p = ServantDayProgress.of(
        servantIds: ['a'],
        isMarked: (id, type) => type == 'lesson_prep',
        preps: const [],
      );
      expect(p.marked, 0);
    });

    test('nobody to mark: no division by zero', () {
      final p = ServantDayProgress.of(
          servantIds: const [], isMarked: (_, __) => false, preps: const []);
      expect(p.share, 0);
    });
  });

  testWidgets('the progress line says how far the Saturday got',
      (tester) async {
    await tester.pumpWidget(_app(const ServantDayProgressLine(
      progress: ServantDayProgress(marked: 12, total: 18, pendingPreps: 3),
    )));
    expect(find.text(AppStrings.servantsMarkedOf(12, 18)), findsOneWidget);
    expect(find.text(AppStrings.prepsWaitingReview(3)), findsOneWidget);
  });

  group('ServantDayRow', () {
    Widget row({VoidCallback? onOpen, VoidCallback? onVisit}) => ServantDayRow(
          name: 'أمين خدمة تجريبي طويل الاسم جدا',
          className: '6 بنات',
          onOpen: onOpen ?? () {},
          slots: [
            _slot(AppStrings.chipPrep),
            _slot(AppStrings.chipService, on: true),
            _slot(AppStrings.chipMeeting),
            _slot(AppStrings.visitShort, onTap: onVisit),
            _slot(AppStrings.confessionShort),
          ],
        );

    testWidgets('five slots in one row, the class under the name',
        (tester) async {
      await tester.pumpWidget(_app(row()));
      expect(find.byType(ServantSlot), findsNWidgets(5));
      final ys = {
        for (final e in find.byType(ServantSlot).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(ys, hasLength(1), reason: 'all on the same line');
      expect(find.textContaining('6 بنات'), findsOneWidget);
    });

    testWidgets('a general servant says so', (tester) async {
      await tester.pumpWidget(_app(ServantDayRow(
        name: 'خادم عام',
        className: null,
        onOpen: () {},
        slots: [_slot(AppStrings.chipPrep)],
      )));
      expect(
          find.textContaining(AppStrings.generalServantShort), findsOneWidget);
    });

    testWidgets('under a class header the class is not repeated',
        (tester) async {
      await tester.pumpWidget(_app(ServantDayRow(
        name: 'خادم تجريبي',
        className: '6 بنات',
        showClass: false,
        onOpen: () {},
        slots: [_slot(AppStrings.chipPrep)],
      )));
      expect(find.textContaining('6 بنات'), findsNothing);
      expect(
          find.textContaining(AppStrings.generalServantShort), findsNothing);
    });

    testWidgets('taps: a slot toggles, the name opens the servant',
        (tester) async {
      var visit = 0;
      var opened = 0;
      await tester
          .pumpWidget(_app(row(onVisit: () => visit++, onOpen: () => opened++)));
      await tester.tap(find.text(AppStrings.visitShort));
      await tester.tap(find.textContaining('6 بنات'));
      expect(visit, 1);
      expect(opened, 1);
    });

    testWidgets('fits a small phone at large text', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(row(), scale: 1.5));
      expect(tester.takeException(), isNull);
    });
  });

  group('a نشاط ترفيهي in «حضور الخدام»', () {
    testWidgets('the prep slot is greyed out and ignores taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(
        ServantSlot(
          label: AppStrings.chipPrep,
          icon: Icons.circle_outlined,
          color: AppColors.success,
          on: false,
          enabled: false,
          onTap: () => taps++,
        ),
      ));
      await tester.tap(find.text(AppStrings.chipPrep), warnIfMissed: false);
      expect(taps, 0);
      expect(find.byIcon(Icons.remove_rounded), findsOneWidget);
    });

    testWidgets('an enabled slot still reacts', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(_slot('خدمة', onTap: () => taps++)));
      await tester.tap(find.text('خدمة'));
      expect(taps, 1);
    });

    testWidgets('the banner and the tag fit a small phone at large text',
        (tester) async {
      await tester.pumpWidget(_app(
        const Column(children: [ActivityDayBanner(), ActivityDayTag()]),
        scale: 1.6,
      ));
      expect(
          find.text(
              AppStrings.activityServantsBanner(AppStrings.breakActivity)),
          findsOneWidget);
      expect(find.text(AppStrings.activityDayTag), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the monthly report entry', () {
    testWidgets('is a clear card that opens the report', (tester) async {
      var opened = 0;
      await tester.pumpWidget(_app(
        ServantReportEntryCard(onTap: () => opened++),
        scale: 1.6,
      ));
      expect(find.text(AppStrings.monthReportTitle), findsOneWidget);
      expect(find.text(AppStrings.monthReportHint), findsOneWidget);
      await tester.tap(find.text(AppStrings.monthReportTitle));
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
