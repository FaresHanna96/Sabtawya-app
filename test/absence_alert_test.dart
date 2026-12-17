import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/app_notification.dart';
import 'package:sabtawya/features/settings/absence_alert_tile.dart';

void main() {
  group('AppNotification', () {
    test('reads the child an absence alert is about', () {
      final n = AppNotification.fromMap({
        'id': 'n1',
        'kind': 'absence_child',
        'title': 'مخدوم غايب',
        'body': 'مينا غاب سبتين ورا بعض',
        'created_at': '2026-11-18T10:00:00Z',
        'ref_id': 'class-1',
        'child_id': 'child-1',
      });
      expect(n.childId, 'child-1');
      expect(n.refId, 'class-1');
    });

    test('older entries have no child', () {
      final n = AppNotification.fromMap({
        'id': 'n2',
        'kind': 'child_added',
        'title': 't',
        'body': 'b',
        'created_at': '2026-11-18T10:00:00Z',
      });
      expect(n.childId, isNull);
    });
  });

  group('alert levels', () {
    test('accepts one to four numbers between 1 and 20', () {
      expect(AbsenceAlertTile.parseLevels('2,3'), [2, 3]);
      expect(AbsenceAlertTile.parseLevels(' 3 ، 2 '), [2, 3]);
      expect(AbsenceAlertTile.parseLevels('2,2,3'), [2, 3]);
      expect(AbsenceAlertTile.parseLevels('4'), [4]);
    });

    test('refuses anything else', () {
      expect(AbsenceAlertTile.parseLevels(''), isNull);
      expect(AbsenceAlertTile.parseLevels('0'), isNull);
      expect(AbsenceAlertTile.parseLevels('21'), isNull);
      expect(AbsenceAlertTile.parseLevels('a,2'), isNull);
      expect(AbsenceAlertTile.parseLevels('1,2,3,4,5'), isNull);
    });
  });

  testWidgets('the settings tile shows the stored levels as chips and saves the choice',
      (tester) async {
    var saved = '';
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(
        snackBarTheme:
            const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: AbsenceAlertTile(
              load: () async => '2,4',
              save: (v) async => saved = v,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('يغيب 2 و4'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, '3 سبوت'));
    await tester.pump();
    expect(find.textContaining('يغيب 2 و3 و4'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, '4 سبوت'));
    await tester.pump();

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(saved, '2,3');
  });

  testWidgets('the settings row says the choice, and changes it in a sheet',
      (tester) async {
    var stored = '2,3';
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: AbsenceAlertRow(
            load: () async => stored,
            save: (v) async => stored = v,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('بعد 2 و3 سبوت متتالية'), findsOneWidget);

    await tester.tap(find.byType(AbsenceAlertRow));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '4 سبوت'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(stored, '2,3,4');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('بعد 2 و3 و4 سبوت متتالية'), findsOneWidget);
  });

  testWidgets('a row that did not load says so and can try again',
      (tester) async {
    var offline = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AbsenceAlertRow(
          load: () async => offline ? throw Exception('offline') : '1',
          save: (_) async {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.absenceAlertNotLoaded), findsOneWidget);

    offline = false;
    await tester.tap(find.byType(AbsenceAlertRow));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('بعد سبت غياب واحد'), findsOneWidget);
  });

  testWidgets('at most four levels, and at least one', (tester) async {
    var saved = '';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: AbsenceAlertTile(
              load: () async => '1,2,3,4',
              save: (v) async => saved = v,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '5 سبوت'));
    await tester.pump();
    expect(find.text('اختر حتى 4 أعداد فقط'), findsOneWidget);

    for (final n in ['سبت واحد', '2 سبوت', '3 سبوت', '4 سبوت']) {
      await tester.tap(find.widgetWithText(FilterChip, n));
      await tester.pump();
    }
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(saved, '');
    expect(find.text('اختر عددًا واحدًا على الأقل'), findsOneWidget);
  });
}
