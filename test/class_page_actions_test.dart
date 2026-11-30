import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/class_health.dart';
import 'package:sabtawya/features/classes/class_page_actions.dart';
import 'package:sabtawya/features/classes/class_saturday_status.dart';
import 'package:sabtawya/features/dashboard/class_health_section.dart';

Widget _rtl(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

ClassQuickAction _action(String label, {VoidCallback? onTap, int index = 0}) =>
    ClassQuickAction(
      icon: Icons.circle,
      label: label,
      color: Colors.orange,
      index: index,
      onTap: onTap ?? () {},
    );

void main() {
  group('ClassQuickAction', () {
    testWidgets('names what it opens, and opens it', (tester) async {
      var opened = 0;
      await tester.pumpWidget(_rtl(SizedBox(
        width: 90,
        child: _action(AppStrings.quickHistory, onTap: () => opened++),
      )));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(AppStrings.quickHistory), findsOneWidget);
      await tester.tap(find.byType(ClassQuickAction));
      expect(opened, 1);
    });

    testWidgets('a screen reader hears the full name', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_rtl(ClassQuickAction(
        icon: Icons.person_add_alt_1_rounded,
        label: AppStrings.quickAddChild,
        semanticLabel: AppStrings.addNewChild,
        color: Colors.green,
        primary: true,
        onTap: () {},
      )));
      await tester.pump(const Duration(seconds: 1));
      expect(find.bySemanticsLabel(AppStrings.addNewChild), findsOneWidget);
      handle.dispose();
    });

    testWidgets('reduced motion: the icon is there at once, nothing moves',
        (tester) async {
      await tester.pumpWidget(_rtl(
        ClassQuickAction(
          icon: Icons.forum_rounded,
          label: AppStrings.quickMessage,
          color: Colors.green,
          index: 3,
          onTap: () {},
        ),
        still: true,
      ));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byIcon(Icons.forum_rounded), findsOneWidget);
    });

    testWidgets('four in a row fit a narrow phone at large text',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_rtl(SizedBox(
        width: 300,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, label) in [
              AppStrings.quickHistory,
              AppStrings.quickMessage,
              AppStrings.quickContacts,
              AppStrings.quickAddChild,
            ].indexed)
              Expanded(child: _action(label, index: i)),
          ],
        ),
      )));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });

  group('ClassSaturdayStatus on the navy header', () {
    testWidgets('not recorded yet: the gold button records', (tester) async {
      var recorded = 0;
      await tester.pumpWidget(_rtl(SizedBox(
        width: 340,
        child: ClassSaturdayStatus(
          recorded: false,
          day: '28 نوفمبر',
          onRecord: () => recorded++,
          onDark: true,
        ),
      )));
      expect(find.text(AppStrings.classNotRecordedOn('28 نوفمبر')),
          findsOneWidget);
      await tester.tap(find.text(AppStrings.recordNow));
      expect(recorded, 1);
    });

    testWidgets('recorded: who came, with the share', (tester) async {
      await tester.pumpWidget(_rtl(SizedBox(
        width: 340,
        child: ClassSaturdayStatus(
          recorded: true,
          day: '28 نوفمبر',
          present: 6,
          children: 10,
          onRecord: () {},
          onDark: true,
        ),
      )));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(AppStrings.presentOutOf(6, 10)), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
    });
  });

  group('ClassHealthDetail on the class page', () {
    const health = ClassHealth(
      classId: 'c',
      className: '6 بنات',
      servantsCount: 1,
      activeChildren: 10,
      held: 4,
      taken: 3,
      takenLate: 0,
      prepExpected: 4,
      prepSubmitted: 2,
      prepAccepted: 2,
      absent2plus: 0,
      absentFollowed: 0,
      attendancePct: 70,
    );

    Widget card({required bool inClass}) => _rtl(SingleChildScrollView(
          child: ClassHealthDetail(health: health, inClass: inClass),
        ));

    testWidgets('the four measures stay folded until «التفاصيل»',
        (tester) async {
      await tester.pumpWidget(card(inClass: true));
      expect(find.text(AppStrings.healthPresent), findsNothing);
      await tester.tap(find.text(AppStrings.showDetails));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.healthPresent), findsOneWidget);
      expect(find.text(AppStrings.healthPrep), findsOneWidget);
      await tester.tap(find.text(AppStrings.hideDetails));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.healthPresent), findsNothing);
    });

    testWidgets('elsewhere the measures show at once, with no toggle',
        (tester) async {
      await tester.pumpWidget(card(inClass: false));
      expect(find.text(AppStrings.healthPresent), findsOneWidget);
      expect(find.text(AppStrings.showDetails), findsNothing);
    });
  });
}
