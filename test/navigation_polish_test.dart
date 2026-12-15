import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/pill_tabs.dart';
import 'package:sabtawya/core/widgets/soft_transitions.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';

Widget _app(Widget home, {bool still = false}) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
      ),
      home: home,
    );

void main() {
  group('header', () {
    test('rounded below, with a shadow once content is under it', () {
      final bar = AppTheme.light().appBarTheme;
      expect(bar.shape, AppTheme.headerShape);
      expect(bar.scrolledUnderElevation, greaterThan(0));
    });

    testWidgets('the back button is the rounded chip, and goes back',
        (tester) async {
      await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(appBar: AppBar()),
            ),
          ),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackChip));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });
  });

  group('tabs', () {
    test('white on the header, navy on a page', () {
      const tabs = [Tab(text: 'a'), Tab(text: 'b')];
      expect(pillTabs(tabs: tabs, onDark: true).labelColor, Colors.white);
      expect(pillTabs(tabs: tabs).labelColor, AppColors.navy);
    });

    test('long labels scroll when asked', () {
      final bar = pillTabs(tabs: const [Tab(text: 'a')], scrollable: true);
      expect(bar.isScrollable, isTrue);
      expect(bar.tabAlignment, TabAlignment.center);
    });
  });

  group('transitions', () {
    Future<Finder> push(WidgetTester tester, {required bool still}) async {
      await tester.pumpWidget(_app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(builder: (_) => const Text('next')),
            ),
            child: const Text('open'),
          ),
        ),
        still: still,
      ));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      return find.text('next');
    }

    testWidgets('the page comes in from the left in Arabic', (tester) async {
      final next = await push(tester, still: false);
      final start = tester.getTopLeft(next).dx;
      await tester.pumpAndSettle();
      expect(start, lessThan(tester.getTopLeft(next).dx));
    });

    testWidgets('reduced motion: it is in place at once', (tester) async {
      final next = await push(tester, still: true);
      final start = tester.getTopLeft(next);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(next), start);
    });

    testWidgets('reducedMotion follows the phone', (tester) async {
      late bool value;
      await tester.pumpWidget(_app(
        Builder(builder: (context) {
          value = reducedMotion(context);
          return const SizedBox();
        }),
        still: true,
      ));
      expect(value, isTrue);
    });
  });

  group('attendance', () {
    testWidgets('each practice button is a full finger tall', (tester) async {
      final year = AttendanceYear(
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
      await tester.pumpWidget(_app(Scaffold(
        body: AttendanceEntryCard(
          entry: AttendanceEntry.from(
            child: const Child(
              id: 'a',
              classId: 'c',
              fullName: 'مخدوم',
              gender: Gender.boy,
              isActive: true,
            ),
            year: year,
            record: null,
          ),
          enabled: true,
          onToggle: (_) {},
        ),
      )));
      await tester.pumpAndSettle();
      // Each column of the card is pressed anywhere on it.
      final marks = find.descendant(
        of: find.byType(AttendanceEntryCard),
        matching: find.byType(InkWell),
      );
      expect(marks, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        final size = tester.getSize(marks.at(i));
        expect(size.height, greaterThanOrEqualTo(44));
        expect(size.width, greaterThanOrEqualTo(44));
      }
    });
  });
}
