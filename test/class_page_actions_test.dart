import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/features/classes/class_page_actions.dart';

Widget _rtl(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

void main() {
  group('ClassHistoryCard', () {
    testWidgets('says what it opens, and opens it', (tester) async {
      var opened = 0;
      await tester.pumpWidget(_rtl(ClassHistoryCard(onTap: () => opened++)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(AppStrings.classAttendanceHistory), findsOneWidget);
      expect(find.text(AppStrings.classAttendanceHistoryHint), findsOneWidget);
      await tester.tap(find.byType(ClassHistoryCard));
      expect(opened, 1);
    });

    testWidgets('reduced motion: nothing keeps moving', (tester) async {
      await tester.pumpWidget(
          _rtl(ClassHistoryCard(onTap: () {}), still: true));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('AddChildCard', () {
    testWidgets('says what it adds, and adds', (tester) async {
      var added = 0;
      await tester.pumpWidget(_rtl(AddChildCard(onTap: () => added++)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(AppStrings.addNewChild), findsOneWidget);
      expect(find.text(AppStrings.addNewChildHint), findsOneWidget);
      await tester.tap(find.byType(AddChildCard));
      expect(added, 1);
    });

    testWidgets('reduced motion: nothing keeps moving', (tester) async {
      await tester.pumpWidget(_rtl(AddChildCard(onTap: () {}), still: true));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('large text on a narrow phone still fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_rtl(SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClassHistoryCard(onTap: () {}),
            AddChildCard(onTap: () {}),
          ],
        ),
      )));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });
}
