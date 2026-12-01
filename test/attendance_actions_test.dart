// The floating «إجراءات» button of the attendance sheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';

void main() {
  final log = <String>[];
  var open = false;

  setUp(() {
    log.clear();
    open = false;
  });

  Future<void> pump(
    WidgetTester tester, {
    bool mini = false,
    bool still = false,
  }) {
    return tester.pumpWidget(MaterialApp(
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: Directionality(textDirection: TextDirection.rtl, child: app!),
      ),
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          floatingActionButton: AttendanceActions(
            open: open,
            mini: mini,
            onOpenChanged: (v) => setState(() {
              log.add('open $v');
              open = v;
            }),
            actions: [
              for (final label in ['أ', 'ب'])
                AttendanceAction(
                  key: ValueKey(label),
                  icon: Icons.star,
                  label: label,
                  onTap: () => log.add(label),
                ),
            ],
          ),
        ),
      ),
    ));
  }

  testWidgets('closed shows only the button', (tester) async {
    await pump(tester);
    expect(find.text(AppStrings.sheetActions), findsOneWidget);
    expect(find.text('أ'), findsNothing);
  });

  testWidgets('opens, and an item closes it before acting', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('attendanceActions')));
    await tester.pumpAndSettle();
    expect(find.text('أ'), findsOneWidget);
    expect(find.text('ب'), findsOneWidget);

    await tester.tap(find.text('ب'));
    await tester.pumpAndSettle();
    expect(log, ['open true', 'open false', 'ب']);
    expect(find.text('ب'), findsNothing);
  });

  testWidgets('beside the save button it is a small round one', (tester) async {
    await pump(tester, mini: true);
    expect(find.text(AppStrings.sheetActions), findsNothing);
    expect(find.byTooltip(AppStrings.sheetActions), findsOneWidget);
  });

  testWidgets('reduced motion: the items are there at once', (tester) async {
    open = true;
    await pump(tester, still: true);
    await tester.pump();
    for (final label in ['أ', 'ب']) {
      expect(find.text(label), findsOneWidget);
      expect(
        find.ancestor(of: find.text(label), matching: find.byType(Opacity)),
        findsNothing,
      );
    }
  });
}
