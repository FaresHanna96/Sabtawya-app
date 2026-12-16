// The birthdays PowerPoint: month by month, class by class, with its own
// moving balloons and candles.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/services/birthday_slides.dart';
import 'package:sabtawya/data/services/excel_service.dart';
import 'package:sabtawya/features/children/birthday_screen.dart';

import 'support/pptx_reader.dart';

BirthdayRow _row(String name, int month, int day, String className) =>
    BirthdayRow(
      name: name,
      birthDate: DateTime(2016, month, day),
      turningAge: 10,
      className: className,
    );

void main() {
  test('one month: its classes in their order, each name with its day', () {
    final slides = PptxReader(BirthdaySlides.build(
      [
        _row('مارينا', 11, 2, '3 بنات'),
        _row('أبانوب', 11, 5, '3 ولاد'),
        _row('بيشوي', 11, 20, '3 ولاد'),
      ],
      who: 'المخدومين',
      classes: ['3 ولاد', '3 بنات'],
    )!)
        .words;
    expect(slides, hasLength(4));
    expect(slides.first,
        containsAll(['أعياد ميلاد نوفمبر', 'المخدومين', '3 أعياد ميلاد']));
    expect(slides[1], containsAllInOrder(['3 ولاد', '5', 'أبانوب', '20']));
    expect(slides[2], containsAllInOrder(['3 بنات', '2', 'مارينا']));
    expect(slides.last, [AppStrings.birthdaySlidesWish]);
  });

  test('several months: a cover for each that has a birthday', () {
    final slides = PptxReader(BirthdaySlides.build(
      [
        _row('أبانوب', 1, 5, '3 ولاد'),
        _row('بيشوي', 3, 1, '3 ولاد'),
      ],
      who: 'المخدومين',
      classes: ['3 ولاد'],
    )!)
        .words;
    expect(slides, hasLength(6));
    expect(slides.first, contains(AppStrings.birthdaysTitle));
    expect(slides[1], contains('أعياد ميلاد يناير'));
    expect(slides[2], contains('أبانوب'));
    expect(slides[3], contains('أعياد ميلاد مارس'));
    expect(slides[4], contains('بيشوي'));
  });

  test('servants come by date, not by class', () {
    final slides = PptxReader(BirthdaySlides.build(
      [_row('مينا', 11, 2, '3 بنات'), _row('مريم', 11, 5, '')],
      who: 'الخدام',
    )!)
        .words;
    expect(slides, hasLength(3));
    expect(slides[1], containsAllInOrder(['مينا', 'مريم']));
    expect(slides[1], isNot(contains('3 بنات')));
  });

  test('nobody, no file', () {
    expect(BirthdaySlides.build(const [], who: 'الخدام'), isNull);
  });

  test('balloons and candles keep moving, and a click brings each name', () {
    final names = ['أبانوب', 'بيشوي', 'كيرلس'];
    final file = PptxReader(BirthdaySlides.build(
      [for (final (i, n) in names.indexed) _row(n, 11, i + 1, '3 ولاد')],
      who: 'المخدومين',
      classes: ['3 ولاد'],
    )!);
    expect(file.stray, isEmpty);
    expect(file.size, 'cx="9144000" cy="6858000" type="screen4x3"');
    expect(file.comesIn(2), names);
    // Moving before the first click, not waiting for it.
    expect(file.slide(2).split('clickEffect').first, contains('animMotion'));
    expect(file.slide(1), contains('animMotion'));
    expect(file.slide(1), contains('animScale'));
    expect(file.slide(1), contains('repeatCount="indefinite"'));
  });

  testWidgets('the export button offers Excel or the slides', (tester) async {
    final picked = <BirthdayExport?>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              picked.add(await chooseBirthdayExport(context,
                  scope: 'ديسمبر • 3 ولاد • 5 أسماء')),
          child: const Text('افتح'),
        ),
      ),
    ));
    for (final (choice, button) in [
      (AppStrings.birthdayExportList, AppStrings.exportMakeSheet),
      (AppStrings.birthdayExportShow, AppStrings.exportMakeSlides),
    ]) {
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      // Says whose birthdays go in the file.
      expect(find.text('ديسمبر • 3 ولاد • 5 أسماء'), findsOneWidget);
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
    }
    expect(picked, [BirthdayExport.list, BirthdayExport.slides]);
  });
}
