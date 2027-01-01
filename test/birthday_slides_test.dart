// The birthdays PowerPoint: month by month, each class called and then a slide
// for every name, all moving by itself.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/services/birthday_slides.dart';
import 'package:sabtawya/data/services/excel_service.dart';
import 'package:sabtawya/features/children/birthday_screen.dart';

import 'support/pptx_reader.dart';

BirthdayRow _row(String name, int month, int day, String className,
        {bool girl = false}) =>
    BirthdayRow(
      name: name,
      birthDate: DateTime(2016, month, day),
      turningAge: 10,
      className: className,
      girl: girl,
    );

void main() {
  test('one month: each class is called, then every name has its slide', () {
    final slides = PptxReader(BirthdaySlides.build(
      [
        _row('مارينا', 11, 2, '3 بنات', girl: true),
        _row('أبانوب', 11, 5, '3 ولاد'),
        _row('بيشوي', 11, 20, '3 ولاد'),
      ],
      who: 'المخدومين',
      classes: ['3 ولاد', '3 بنات'],
    )!)
        .words;
    expect(slides, hasLength(7));
    expect(slides.first,
        containsAll(['أعياد ميلاد نوفمبر', 'المخدومين', '3 أعياد ميلاد']));
    expect(slides[1],
        [AppStrings.birthdaySlidesCall, '3 أولاد', 'أعياد ميلاد نوفمبر']);
    expect(
        slides[2],
        unorderedEquals([
          '3 أولاد - أعياد ميلاد نوفمبر',
          '5',
          'نوفمبر',
          'أبانوب',
          'كل سنة وإنت طيب',
        ]));
    expect(slides[3], containsAll(['20', 'بيشوي']));
    expect(slides[4], contains('3 بنات'));
    expect(slides[5], containsAll(['2', 'مارينا', 'كل سنة وإنتي طيبة']));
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
    expect(slides, hasLength(8));
    expect(slides.first, contains(AppStrings.birthdaysTitle));
    expect(slides[1], contains('أعياد ميلاد يناير'));
    expect(slides[3], contains('أبانوب'));
    expect(slides[4], contains('أعياد ميلاد مارس'));
    expect(slides[6], contains('بيشوي'));
  });

  test('servants come by date, not by class', () {
    final slides = PptxReader(BirthdaySlides.build(
      [_row('مينا', 11, 2, '3 بنات'), _row('مريم', 11, 5, '')],
      who: 'الخدام',
    )!)
        .words;
    expect(slides, hasLength(4));
    expect(slides[1], containsAll(['مينا', 'أعياد ميلاد نوفمبر']));
    expect(slides[2], contains('مريم'));
    expect(slides.expand((s) => s), isNot(contains(contains('3 بنات'))));
  });

  test('nobody, no file', () {
    expect(BirthdaySlides.build(const [], who: 'الخدام'), isNull);
  });

  test('everything moves by itself, and a click only goes on', () {
    final file = PptxReader(BirthdaySlides.build(
      [for (var i = 1; i <= 12; i++) _row('أبانوب', 11, i, '3 ولاد')],
      who: 'المخدومين',
      classes: ['3 ولاد'],
    )!);
    expect(file.stray, isEmpty);
    expect(file.size, 'cx="9144000" cy="6858000" type="screen4x3"');
    expect(file.slide(1), contains('animMotion'));
    expect(file.slide(1), contains('animScale'));
    for (var n = 1; n <= 15; n++) {
      final xml = file.slide(n);
      expect(xml, isNot(contains('clickEffect')));
      expect(xml, contains('repeatCount="indefinite"'));
      // Every shape has its own number, and what moves is there.
      final ids = [
        for (final m in RegExp('<p:cNvPr id="([0-9]+)"').allMatches(xml)) m[1]!,
      ];
      expect(ids.toSet(), hasLength(ids.length));
      for (final m in RegExp('spid="([0-9]+)"').allMatches(xml)) {
        expect(ids, contains(m[1]));
      }
      // The name can be found in PowerPoint's outline.
      expect('type="title"'.allMatches(xml), hasLength(1));
    }
    // Twelve names, each slide opening in its own way.
    expect({
      for (var n = 3; n <= 14; n++)
        RegExp('<p14:[^>]+/>').firstMatch(file.slide(n))![0],
    }, hasLength(12));
  });

  test('a long name gets smaller letters and stays on its pill', () {
    String pill(String name) {
      final xml = PptxReader(BirthdaySlides.build(
        [_row(name, 11, 1, '3 ولاد')],
        who: 'المخدومين',
        classes: ['3 ولاد'],
      )!)
          .slide(3);
      return RegExp('<p:sp>(?:(?!</p:sp>).)*>$name<').firstMatch(xml)![0]!;
    }

    int size(String xml) =>
        int.parse(RegExp('sz="([0-9]+)"').firstMatch(xml)![1]!);
    int width(String xml) =>
        int.parse(RegExp('cx="([0-9]+)"').firstMatch(xml)![1]!);

    final short = pill('مريم هانى');
    final long = pill('شنودة ميلاد فوزي عبد المسيح');
    expect(size(short), 7200);
    expect(size(long), inInclusiveRange(3500, 4100));
    expect(width(short), lessThan(width(long)));
    expect(width(long), lessThanOrEqualTo(9.08 * 914400));
  });

  testWidgets('the export button offers Excel or the slides', (tester) async {
    final picked = <BirthdayExport?>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked.add(await chooseBirthdayExport(context,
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
