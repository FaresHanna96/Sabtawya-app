import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 300,
  bool still = false,
}) {
  return tester.pumpWidget(MaterialApp(
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: app!,
    ),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(child: SizedBox(width: width, child: child)),
      ),
    ),
  ));
}

double? _ring(WidgetTester tester) => tester
    .widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator))
    .value;

void main() {
  group('AttendanceSummary.status', () {
    test('nothing recorded', () {
      expect(AttendanceSummary.status(0, 10),
          (AppStrings.notTakenYet, AppColors.warning));
    });
    test('some recorded', () {
      expect(AttendanceSummary.status(4, 10),
          (AppStrings.partlyTaken, AppColors.coral));
    });
    test('all recorded', () {
      expect(AttendanceSummary.status(10, 10),
          (AppStrings.takenDone, AppColors.success));
    });
  });

  group('AttendanceSummary', () {
    testWidgets('a ring, the count and the status, with no bar',
        (tester) async {
      await _pump(
        tester,
        const AttendanceSummary(present: 2, recorded: 80, total: 80),
      );
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      expect(find.textContaining('80'), findsOneWidget);
      expect(find.text('3%'), findsOneWidget);
      expect(find.text(AppStrings.takenDone), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(_ring(tester), closeTo(2 / 80, 0.001));
    });

    testWidgets('fits a narrow phone with the ⋮ menu, no overflow',
        (tester) async {
      // About the header's inner width on a 320 px phone.
      await _pump(
        tester,
        AttendanceSummary(
          present: 188,
          recorded: 120,
          total: 200,
          trailing: IconButton(
            onPressed: () {},
            icon: const Icon(Icons.more_vert),
          ),
        ),
        width: 276,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(AppStrings.partlyTaken), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
    });

    testWidgets('an empty class shows an empty ring', (tester) async {
      await _pump(
        tester,
        const AttendanceSummary(present: 0, recorded: 0, total: 0),
      );
      await tester.pumpAndSettle();
      expect(_ring(tester), 0);
      expect(find.text(AppStrings.notTakenYet), findsOneWidget);
    });

    testWidgets('jumps straight to a new count under reduced motion',
        (tester) async {
      await _pump(
        tester,
        const AttendanceSummary(present: 1, recorded: 4, total: 4),
        still: true,
      );
      await _pump(
        tester,
        const AttendanceSummary(present: 3, recorded: 4, total: 4),
        still: true,
      );
      await tester.pump();
      expect(find.text('3'), findsOneWidget);
      expect(_ring(tester), 0.75);
    });
  });
}
