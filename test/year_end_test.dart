import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/features/year_end/year_end_data.dart';
import 'package:sabtawya/features/year_end/year_end_screen.dart';

final _year = AttendanceYear.fromMap(const {
  'id': 'y',
  'name': '2026 / 2027',
  'start_date': '2026-10-03',
  'end_date': '2027-06-26',
});

final _data = YearEndData(
  year: _year,
  plan: PromotionPlan.fromMap(const {
    'moves': [
      {'from': '5 ولاد', 'to': '6 ولاد', 'children': 9},
    ],
    'archived': [
      {'name': '6 ولاد', 'to': '6 ولاد 2026 / 2027', 'children': 8},
    ],
    'created': ['3 ولاد'],
  }),
  awards: const [
    YearAward(
        childId: 'c',
        childName: 'مينا',
        className: '6 ولاد',
        title: 'نجم السنة',
        points: 90),
  ],
  servants: const [YearServant(id: 's', name: 'أ. مارك')],
  classNames: const ['3 ولاد', '6 ولاد'],
);

void main() {
  test('the year ends the day after its end date', () {
    expect(yearHasEnded(_year, DateTime(2027, 6, 26, 23, 59)), isFalse);
    expect(yearHasEnded(_year, DateTime(2027, 6, 27)), isTrue);
    expect(closableFrom(_year), DateTime(2027, 6, 27));
  });

  test('offered from a month before the end', () {
    expect(yearEndIsNear(_year, DateTime(2027, 5, 25)), isFalse);
    expect(yearEndIsNear(_year, DateTime(2027, 5, 26)), isTrue);
  });

  Future<List<Map<String, dynamic>>> toLastStep(
      WidgetTester tester, DateTime today) async {
    final calls = <Map<String, dynamic>>[];
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: YearEndWizard(
            data: _data,
            today: today,
            close: ({
              required newYear,
              required servantMoves,
              required awards,
            }) async =>
                calls.add({
              'year': newYear,
              'moves': servantMoves,
              'awards': awards.length,
            }),
          ),
        ),
      ),
    ));
    for (var step = 1; step < 7; step++) {
      // The certificate preview draws on its own; leave it unticked here.
      if (step == 2) {
        await tester.tap(find.text('مينا'));
        await tester.pump();
      }
      await tester.tap(find.text('كمّل'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('7 من 7'), findsOneWidget);
    return calls;
  }

  FilledButton closeButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('closeYear')));

  testWidgets('the close button is off on the end date', (tester) async {
    await toLastStep(tester, DateTime(2027, 6, 26));
    expect(closeButton(tester).onPressed, isNull);
    expect(find.textContaining('الزرار يشتغل من'), findsOneWidget);
  });

  testWidgets('after it, closing sends the next year', (tester) async {
    final calls = await toLastStep(tester, DateTime(2027, 6, 27));
    await tester.tap(find.byKey(const Key('closeYear')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'اقفل السنة').last);
    // The finished page's picture keeps moving, so it never settles.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(calls.single['year']['name'], '2027 / 2028');
    expect(calls.single['year']['startDate'], '2027-10-03');
    expect(calls.single['moves'], isEmpty);
    expect(calls.single['awards'], 0);
    expect(find.text('السنة اتقفلت'), findsOneWidget);
  });
}
