// The bar at the foot of the attendance sheet: «خيارات» and the save.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';

void main() {
  final log = <String>[];
  setUp(log.clear);

  Future<void> pump(
    WidgetTester tester, {
    bool showSave = true,
    bool canSaveNow = true,
    SaveLabel save = const SaveLabel('احفظ'),
  }) {
    return tester.pumpWidget(MaterialApp(
      builder: (context, app) =>
          Directionality(textDirection: TextDirection.rtl, child: app!),
      home: Scaffold(
        bottomNavigationBar: AttendanceDock(
          showSave: showSave,
          onSave: canSaveNow ? () => log.add('save') : null,
          save: save,
          note: 'ملاحظة',
          actions: [
            AttendanceAction(
              key: const ValueKey('a'),
              icon: Icons.star,
              label: 'أ',
              onTap: () => log.add('a'),
            ),
            AttendanceAction(
              key: const ValueKey('b'),
              icon: Icons.star,
              label: 'ب',
              enabled: false,
              onTap: () => log.add('b'),
            ),
          ],
        ),
      ),
    ));
  }

  final shortcuts = find.byKey(const ValueKey('attendanceActions'));

  testWidgets('one tap saves', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('saveAttendance')));
    expect(log, ['save']);
  });

  testWidgets('nothing to save: the button waits', (tester) async {
    await pump(tester, canSaveNow: false);
    await tester.tap(find.byKey(const ValueKey('saveAttendance')));
    expect(log, isEmpty);
  });

  testWidgets('it says what it will write, then that it is written',
      (tester) async {
    await pump(tester,
        save: SaveLabel(AppStrings.saveCounts(2, 7),
            detail: AppStrings.saveRestAbsent));
    expect(find.text('احفظ: 2 حضور، 7 غياب'), findsOneWidget);
    expect(find.text(AppStrings.saveRestAbsent), findsOneWidget);
    expect(find.byIcon(Icons.done_all_rounded), findsNothing);

    await pump(tester,
        canSaveNow: false,
        save: const SaveLabel(AppStrings.savedShort,
            detail: '2 حضور، 7 غياب', saved: true));
    expect(find.text(AppStrings.savedShort), findsOneWidget);
    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
  });

  testWidgets('shortcuts open a sheet, and a choice closes it', (tester) async {
    await pump(tester);
    expect(find.text('أ'), findsNothing);
    await tester.tap(shortcuts);
    await tester.pumpAndSettle();
    expect(find.text('ملاحظة'), findsOneWidget);

    await tester.tap(find.text('ب'));
    await tester.pumpAndSettle();
    expect(log, isEmpty, reason: 'a greyed choice does nothing');

    await tester.tap(find.text('أ'));
    await tester.pumpAndSettle();
    expect(log, ['a']);
    expect(find.text('أ'), findsNothing);
  });

  testWidgets('who cannot save gets the shortcuts by name', (tester) async {
    await pump(tester, showSave: false);
    expect(find.byKey(const ValueKey('saveAttendance')), findsNothing);
    expect(find.text(AppStrings.sheetActions), findsOneWidget);
    expect(shortcuts, findsOneWidget);
  });
}
