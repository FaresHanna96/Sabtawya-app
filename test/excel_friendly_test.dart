import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/data/services/excel_service.dart';

String _text(Data? d) => d?.value?.toString() ?? '';

void main() {
  test('levels: 75 and up, 50 to 74, below 50', () {
    expect(ExcelService.levelOf(75), AppStrings.xlsLevelExcellent);
    expect(ExcelService.levelOf(74.9), AppStrings.xlsLevelGood);
    expect(ExcelService.levelOf(50), AppStrings.xlsLevelGood);
    expect(ExcelService.levelOf(49.9), AppStrings.xlsLevelFollowUp);
  });

  group('class report', () {
    final bytes = ExcelService.classScoresWorkbook(
      const [
        ClassScoreRow(
          className: 'أ',
          children: 10,
          points: 80,
          maxPoints: 100,
          attended: 9,
          held: 10,
        ),
        ClassScoreRow(
          className: 'ب',
          children: 8,
          points: 10,
          maxPoints: 100,
          attended: 2,
          held: 10,
        ),
      ],
      scope: 'الفصل: الكل',
    );
    final book = Excel.decodeBytes(bytes);
    final rows = book.tables.values.first.rows;

    test('opens with a title, the scope and the export date', () {
      expect(_text(rows[0][0]), AppStrings.classReport);
      expect(_text(rows[1][0]), contains('الفصل: الكل'));
      expect(_text(rows[1][0]), contains(AppStrings.xlsExportedOn));
    });

    test('summarises best and weakest class', () {
      final all = [for (final r in rows.take(5)) _text(r[0])].join('\n');
      expect(all, contains('الأفضل حضورًا: أ (90%)'));
      expect(all, contains('الأقل حضورًا: ب (20%)'));
    });

    test('has a «اقرأني» sheet explaining the columns', () {
      final legend = book.tables[AppStrings.xlsHowToRead]!;
      expect(legend.rows.length, greaterThan(3));
    });

    test('the heading row is frozen and filterable', () {
      final zip = ZipDecoder().decodeBytes(bytes);
      final sheet = zip.files
          .where((f) => f.name.startsWith('xl/worksheets/sheet'))
          .map((f) => utf8.decode(f.content as List<int>))
          .firstWhere((x) => x.contains('<autoFilter'));
      expect(sheet, contains('<pane ySplit='));
      expect(sheet, contains('state="frozen"'));
    });
  });

  group('servant reports', () {
    test('year: ranked by commitment, percentages are numbers', () {
      final book = Excel.decodeBytes(ExcelService.servantYearlyWorkbook(
        summaries: const [
          ServantActivitySummary(
            servantId: 'a',
            servantName: 'قليل',
            totalPreps: 0,
            pendingPreps: 0,
            sundaySchoolCount: 1,
            servantMeetingCount: 0,
            visitCount: 0,
            confessionCount: 0,
          ),
          ServantActivitySummary(
            servantId: 'b',
            servantName: 'كتير',
            totalPreps: 2,
            pendingPreps: 0,
            sundaySchoolCount: 4,
            servantMeetingCount: 4,
            visitCount: 4,
            confessionCount: 4,
          ),
        ],
        totalSessions: 4,
      ));
      final rows = book.tables.values.first.rows;
      final header = rows.indexWhere((r) => _text(r[0]) == AppStrings.rank);
      expect(_text(rows[header + 1][1]), 'كتير');
      expect(_text(rows[header + 1][0]), '1');
      expect(rows[header + 1][5]!.value, isNot(isA<TextCellValue>()));
      expect(_text(rows[header + 1][13]), AppStrings.xlsLevelExcellent);
      expect(_text(rows[header + 2][13]), AppStrings.xlsLevelFollowUp);
    });

    test('month: total, rank, and who did not visit', () {
      final book = Excel.decodeBytes(ExcelService.servantMonthlyWorkbook(
        data: const [
          ServantMonthlyReport(
            servantId: 'a',
            servantName: 'مينا',
            sundaySchool: 1,
            servantMeeting: 1,
            prepsCount: 0,
          ),
          ServantMonthlyReport(
            servantId: 'b',
            servantName: 'بيشوي',
            sundaySchool: 4,
            servantMeeting: 2,
            prepsCount: 1,
            visit: 3,
          ),
        ],
        monthLabel: 'نوفمبر 2026',
      ));
      final rows = book.tables.values.first.rows;
      final top = [for (final r in rows.take(6)) _text(r[0])].join('\n');
      expect(top, contains('نوفمبر 2026'));
      expect(top, contains('لم يفتقد هذا الشهر: مينا'));
      final header = rows.indexWhere((r) => _text(r[0]) == AppStrings.rank);
      expect(_text(rows[header + 1][1]), 'بيشوي');
      expect(_text(rows[header + 1][7]), '9'); // 4 + 2 + 3 + 0
    });
  });
}
