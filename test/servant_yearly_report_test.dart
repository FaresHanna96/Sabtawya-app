import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/data/services/excel_service.dart';

String _text(Data? d) => d?.value?.toString() ?? '';

ServantActivitySummary _servant(
  String name, {
  int school = 0,
  int meeting = 0,
  int visits = 0,
  int confessions = 0,
  int preps = 0,
  int pending = 0,
  int classes = 1,
}) =>
    ServantActivitySummary(
      servantId: name,
      servantName: name,
      totalPreps: preps,
      pendingPreps: pending,
      sundaySchoolCount: school,
      servantMeetingCount: meeting,
      visitCount: visits,
      confessionCount: confessions,
      classesCount: classes,
    );

/// Four Saturdays over two months.
final _held = [
  DateTime(2026, 10, 24),
  DateTime(2026, 10, 31),
  DateTime(2026, 11, 7),
  DateTime(2026, 11, 14),
];

class _Report {
  _Report(
    List<ServantActivitySummary> summaries, {
    List<DateTime>? held,
    int activity = 0,
    Map<String, String> classOf = const {},
  }) {
    bytes = ExcelService.servantYearlyWorkbook(
      summaries: summaries,
      heldSaturdays: held ?? _held,
      activitySaturdays: activity,
      classOf: classOf,
    );
    final book = Excel.decodeBytes(bytes);
    sheets = book.tables.length;
    rows = book.tables.values.first.rows;
    header = rows.indexWhere((r) => _text(r[0]) == AppStrings.xlsServantName);
    headings = [for (final c in rows[header]) _text(c)];
    banner = [for (final r in rows.take(header)) _text(r[0])].join('\n');
  }

  late final List<int> bytes;
  late final int sheets;
  late final List<List<Data?>> rows;
  late final int header;
  late final List<String> headings;
  late final String banner;

  /// The rows under the heading: a class's own row has one filled cell.
  List<List<String>> get body => [
        for (final r in rows.skip(header + 1)) [for (final c in r) _text(c)],
      ];

  String get sheetXml => utf8.decode(ZipDecoder()
      .decodeBytes(bytes)
      .files
      .firstWhere((f) => f.name.startsWith('xl/worksheets/sheet'))
      .content as List<int>);

  List<String> get groups => [
        for (final r in body)
          if (r.where((t) => t.isNotEmpty).length == 1)
            r.first.replaceAll('\u200F', ''),
      ];

  List<String> get names => [
        for (final r in body)
          if (r.where((t) => t.isNotEmpty).length > 1) r.first,
      ];

  String cell(String servant, String heading) => body
      .firstWhere((r) => r.first == servant)[headings.indexOf(heading)];
}

void main() {
  test('one sheet; every practice in one column, with what it is out of', () {
    final r = _Report([_servant('مينا')], activity: 1);
    expect(r.sheets, 1);
    expect(r.headings, [
      'اسم الخادم',
      'مدارس الأحد (من 4)',
      'اجتماع الخدمة (من 4)',
      'الافتقاد (من 2)',
      'الاعتراف (من 2)',
      'تحضير مقبول (من 3)',
      'متوسط الالتزام %',
      'المستوى',
    ]);
  });

  test('every practice has its count and percentage; visits and confession '
      'are expected once a month', () {
    final r = _Report([
      _servant('مينا',
          school: 4, meeting: 2, visits: 1, confessions: 1, preps: 3),
    ]);
    expect(r.cell('مينا', 'مدارس الأحد (من 4)'), 'عدد المرات: 4\nالنسبة المئوية: 100%');
    expect(r.cell('مينا', 'اجتماع الخدمة (من 4)'), 'عدد المرات: 2\nالنسبة المئوية: 50%');
    expect(r.cell('مينا', 'الافتقاد (من 2)'), 'عدد المرات: 1\nالنسبة المئوية: 50%');
    expect(r.cell('مينا', 'الاعتراف (من 2)'), 'عدد المرات: 1\nالنسبة المئوية: 50%');
    expect(r.cell('مينا', 'تحضير مقبول (من 4)'), 'عدد المرات: 3\nالنسبة المئوية: 75%');
    // (100 + 50 + 50) / 3.
    expect(r.cell('مينا', 'متوسط الالتزام %'), '66.7');
    expect(r.cell('مينا', 'المستوى'), AppStrings.xlsLevelGood);
  });

  test('confession and preps are shown, but not in the commitment', () {
    final r = _Report([_servant('مينا', confessions: 2, preps: 4)]);
    expect(r.cell('مينا', 'الاعتراف (من 2)'),
        'عدد المرات: 2\nالنسبة المئوية: 100%');
    expect(r.cell('مينا', 'متوسط الالتزام %'), '0');
  });

  test('more than expected never counts for more than 100%', () {
    final r = _Report([_servant('مينا', visits: 9, preps: 9)]);
    expect(r.cell('مينا', 'الافتقاد (من 2)'), 'عدد المرات: 9\nالنسبة المئوية: 100%');
    expect(r.cell('مينا', 'تحضير مقبول (من 4)'), 'عدد المرات: 9\nالنسبة المئوية: 100%');
    expect(r.cell('مينا', 'متوسط الالتزام %'), '33.3');
  });

  test('no prep is expected on an activity Saturday, or of a general servant',
      () {
    final r = _Report(
      [_servant('ا', preps: 1), _servant('ب', classes: 0, preps: 1)],
      activity: 2,
    );
    expect(r.cell('ا', 'تحضير مقبول (من 2)'), 'عدد المرات: 1\nالنسبة المئوية: 50%');
    expect(r.cell('ب', 'تحضير مقبول (من 2)'), 'عدد المرات: 1');
  });

  test('under their class in the app order, best first; general servants last',
      () {
    final r = _Report(
      [
        _servant('عام', classes: 0, school: 4),
        _servant('رابعة', school: 4),
        _servant('قليل'),
        _servant('كتير', school: 4, meeting: 4),
      ],
      classOf: {'رابعة': '4 ولاد', 'قليل': '3 بنات', 'كتير': '3 بنات'},
    );
    expect(r.groups, [
      '3 بنات   •   متوسط الالتزام: 33%',
      '4 ولاد   •   متوسط الالتزام: 33%',
      '${AppStrings.generalServantsGroup}   •   متوسط الالتزام: 33%',
    ]);
    expect(r.names, ['كتير', 'قليل', 'رابعة', 'عام']);
    // Each class's row is one bar over the whole table.
    final xml = r.sheetXml;
    for (final (i, row) in r.body.indexed) {
      if (row.where((t) => t.isNotEmpty).length > 1) continue;
      final n = r.header + 2 + i;
      expect(xml, contains('ref="A$n:H$n"'));
    }
  });

  test('waiting preps have a column only when there are some', () {
    expect(_Report([_servant('ا')]).headings,
        isNot(contains(AppStrings.prepPending)));
    final r = _Report([_servant('ا', pending: 2), _servant('ب')]);
    expect(r.cell('ا', AppStrings.prepPending), '2');
  });

  test('the levels, the weakest names first, and what commitment means', () {
    final r = _Report([
      _servant('ضعيف'),
      _servant('قوي', school: 4, meeting: 4, visits: 2, confessions: 2),
      _servant('متوسط', school: 4),
    ]);
    expect(r.banner, contains('ضعيف، متوسط'));
    expect(r.banner, contains('ممتاز (75% أو أكتر): 1'));
    expect(r.banner, contains('جيد (50% لـ 74%): 0'));
    expect(r.banner, contains('محتاج متابعة (أقل من 50%): 2'));
    expect(r.banner, contains('متوسط الالتزام: 44%'));
    expect(r.banner, contains(AppStrings.xlsServantCommitmentMeaning));
    expect(r.banner, contains('كل سبت (4)'));
    expect(r.banner, contains('مرة كل شهر (2)'));
    expect(r.banner, isNot(contains('متوسط الحضور')));
  });

  test('no Saturday held yet: zeros, no error', () {
    final r = _Report([_servant('مينا')], held: const []);
    expect(r.cell('مينا', 'متوسط الالتزام %'), '0');
    expect(r.cell('مينا', 'تحضير مقبول (من 0)'), 'عدد المرات: 0');
  });

  test('reads right to left, prints landscape on one page width', () {
    final xml = _Report([_servant('مينا')]).sheetXml;
    expect(xml, contains('<pageSetUpPr fitToPage="1"/>'));
    expect(
        xml,
        contains('<pageSetup paperSize="9" orientation="landscape" '
            'fitToWidth="1" fitToHeight="0"/>'));
    expect(xml, contains('<sheetView rightToLeft="1" '));
    // The order Excel requires, or it reports a damaged file.
    expect(xml.indexOf('<sheetPr'), lessThan(xml.indexOf('<sheetViews')));
    expect(xml.indexOf('<pageMargins'), lessThan(xml.indexOf('<pageSetup ')));
    // Sorting would mix the classes, so there are no filter buttons; the
    // heading still stays in view.
    expect(xml, isNot(contains('<autoFilter')));
    expect(xml, contains('state="frozen"'));
    // Room for the two lines of a practice.
    expect(xml, contains('ht="36.00"'));
  });
}
