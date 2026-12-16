// Builds a workbook laid out like the Google grades sheet. Made-up names only.
import 'package:excel/excel.dart';

const sheetStages = {
  'المرحلة الأولى': ['مقدمة', '1 - ج1', '1 - ج2', '2', '3', '4', '5', '6'],
  'المرحلة التانية': ['7', '8 - ج1', '8 - ج2', '9 - ج1', '9 - ج2', '10', '11'],
  'المرحلة التالتة': ['12 - ج1', '12 - ج2', '13', '14', '15', '16', '17'],
  'المرحلة الرابعة': [
    '18', '19', '20', '21', '22 - ج1', '22 - ج2', '23', '24', //
  ],
};

/// One line of «الدرجات»: the marks from the first paper on, each an int,
/// double, String, null (blank) or a [CellValue] as it is.
class GradeLine {
  const GradeLine(this.name, this.className, [this.marks = const []]);

  final String? name;
  final String className;
  final List<Object?> marks;
}

CellValue? _cell(Object? value) => switch (value) {
      null => null,
      final CellValue v => v,
      final int v => IntCellValue(v),
      final double v => DoubleCellValue(v),
      _ => TextCellValue('$value'),
    };

/// [stageTotal] overrides the «من …» of the first stage's total.
List<int> gradesSheet(
  List<GradeLine> lines, {
  Map<String, List<String>> stages = sheetStages,
  String tab = 'الدرجات',
  int? stageTotal,
  List<double>? levels = const [0.85, 0.5, 0.01],
}) {
  final book = Excel.createExcel();
  final sheet = book[tab];
  void put(int row, int column, Object? value) {
    final cell = _cell(value);
    if (cell == null) return;
    sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row), cell);
  }

  put(0, 0, 'اسم جديد؟ اكتبه تحت');
  put(1, 0, '#');
  put(1, 1, 'الاسم');
  put(1, 2, 'الفصل');
  final paperColumns = <int>[];
  var column = 3;
  for (final (i, s) in stages.entries.indexed) {
    put(0, column, s.key);
    for (final title in s.value) {
      put(1, column, title);
      paperColumns.add(column++);
    }
    final total = i == 0 ? stageTotal ?? 10 * s.value.length : null;
    put(1, column++, 'مجموع ${s.key}\n(من ${total ?? 10 * s.value.length})');
    put(1, column++, 'مستوى ${s.key}');
  }
  put(0, column, 'السنة كلها');
  put(1, column, 'المجموع الكلي\n(من 300)');
  put(1, column + 1, 'النسبة');
  put(1, column + 2, 'المستوى العام');

  for (final (i, line) in lines.indexed) {
    put(i + 2, 0, i + 1);
    put(i + 2, 1, line.name);
    put(i + 2, 2, line.className);
    for (final (j, mark) in line.marks.indexed) {
      put(i + 2, paperColumns[j], mark);
    }
    put(i + 2, column, const FormulaCellValue('SUM(D3:K3)'));
  }

  if (levels != null) {
    final tab = book['المستويات'];
    for (final (i, row) in [
      ['المستوى', 'من نسبة'],
      ['مستوى اول', levels[0]],
      ['مستوى تانى', levels[1]],
      ['مستوى تالت', levels[2]],
    ].indexed) {
      for (final (j, v) in row.indexed) {
        tab.updateCell(
            CellIndex.indexByColumnRow(columnIndex: j, rowIndex: i), _cell(v)!);
      }
    }
  }
  return book.encode()!;
}
