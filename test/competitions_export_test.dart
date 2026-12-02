import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/services/excel_service.dart';

Child _child(String id, String name) => Child(
      id: id,
      classId: 'c1',
      fullName: name,
      gender: Gender.boy,
      isActive: true,
    );

Competition _comp(String id, String title, DateTime d) => Competition(
      id: id,
      title: title,
      weekDate: d,
      maxMark: 10,
      createdBy: 'u',
      createdAt: d,
    );

CompetitionMark _mark(String comp, String child, int mark) => CompetitionMark(
      id: '$comp$child',
      competitionId: comp,
      childId: child,
      mark: mark,
      markedBy: 'u',
      markedAt: DateTime(2026),
    );

void main() {
  test(
      'cumulative sheet is ordered by total, highest first, with one sheet '
      'per competition', () {
    final bytes = ExcelService.competitionsWorkbook(
      competitions: [
        _comp('a', 'الأولى', DateTime(2026, 10, 10)),
        _comp('b', 'الثانية', DateTime(2026, 10, 17)),
      ],
      children: [_child('1', 'أ'), _child('2', 'ب'), _child('3', 'ج')],
      marks: [
        _mark('a', '1', 5),
        _mark('b', '1', 4),
        _mark('a', '2', 9),
        _mark('b', '2', 8),
        _mark('a', '3', 9),
      ],
      classNameOf: (_) => 'فصل',
    );
    final book = Excel.decodeBytes(bytes);
    expect(book.tables.length, 3);
    final rows = book.tables['المجموع التراكمي']!.rows
        .skipWhile((r) => r[0]?.value?.toString() != AppStrings.rank)
        .toList();
    String name(int r) => rows[r][1]!.value.toString();
    expect(name(1), 'ب'); // 17
    expect(name(2), 'أ'); // 5 + 4 = 9, tied with ج, so by name
    expect(name(3), 'ج'); // 9
  });

  test('reports-screen exports keep the on-screen order and rank by position',
      () {
    // The table under the title lines.
    List<List<Data?>> table(List<List<Data?>> rows) => rows
        .skipWhile((r) => r[0]?.value?.toString() != AppStrings.rank)
        .toList();
    final children = table(Excel.decodeBytes(ExcelService.childScoresWorkbook(const [
      ChildScoreRow(
          className: 'فصل', childName: 'أ', attended: 3, total: 4, points: 50),
      ChildScoreRow(
          className: 'فصل', childName: 'ب', attended: 1, total: 4, points: 20),
    ])).tables.values.first.rows);
    expect(children.length, 3); // header + 2
    expect(children[1][0]!.value.toString(), '1');
    expect(children[1][2]!.value.toString(), 'أ');
    expect(children[2][0]!.value.toString(), '2');
    expect(double.parse(children[2][6]!.value.toString()), 25); // 1 / 4
    expect(children[2][7]!.value.toString(), AppStrings.xlsLevelFollowUp);

    final classes = table(Excel.decodeBytes(ExcelService.classScoresWorkbook(const [
      ClassScoreRow(
        className: 'س',
        children: 10,
        points: 80,
        maxPoints: 100,
        attended: 6,
        held: 10,
      ),
    ])).tables.values.first.rows);
    expect(classes[1][1]!.value.toString(), 'س');
    // Attendance (6 of 10 Saturdays), not points (80 of 100).
    expect(double.parse(classes[1][4]!.value.toString()), 60);
  });

  test('exports are formatted as a table: styled header and banded body', () {
    final bytes = ExcelService.childrenTemplate();
    final sheet = Excel.decodeBytes(bytes).tables.values.first;
    final header = sheet
        .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2))
        .cellStyle;
    expect(header?.isBold, isTrue);
    expect(header?.backgroundColor.colorHex, 'FF1F3A5F');
    final body = sheet
        .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 3))
        .cellStyle;
    expect(body?.topBorder.borderStyle, BorderStyle.Thin);
  });
}
