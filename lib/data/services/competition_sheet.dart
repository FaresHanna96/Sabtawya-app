import 'package:excel/excel.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/arabic_sort.dart';
import '../models/competition.dart';
import 'competition_board.dart';

class SheetPaper {
  const SheetPaper(this.title);

  final String title;

  /// Every paper of the sheet is out of 10.
  int get maxMark => 10;
}

class SheetStage {
  const SheetStage(this.name, this.papers);

  final String name;
  final List<SheetPaper> papers;
}

/// One child of the sheet.
class SheetRow {
  const SheetRow({
    required this.row,
    required this.name,
    required this.className,
    required this.marks,
  });

  /// The line's number in the sheet, from 1.
  final int row;
  final String name;
  final String className;

  /// (stage, paper) → mark, both from 0. A blank is not here.
  final Map<(int, int), int> marks;
}

/// A cell that isn't a whole mark: left out, and shown.
class SheetBadCell {
  const SheetBadCell({
    required this.row,
    required this.name,
    required this.paper,
    required this.text,
  });

  final int row;
  final String name;
  final String paper;
  final String text;
}

/// The Google grades sheet, read from its «الدرجات» tab.
class CompetitionSheet {
  const CompetitionSheet({
    required this.stages,
    required this.rows,
    required this.bad,
    required this.levels,
  });

  final List<SheetStage> stages;
  final List<SheetRow> rows;
  final List<SheetBadCell> bad;
  final CompetitionLevels levels;

  int get markCount => rows.fold(0, (sum, r) => sum + r.marks.length);

  /// How many papers there are up to the last one that has a mark.
  int get gradedPapers {
    final marked = {for (final r in rows) ...r.marks.keys};
    var count = 0;
    var last = 0;
    for (final (i, s) in stages.indexed) {
      for (var j = 0; j < s.papers.length; j++) {
        count++;
        if (marked.contains((i, j))) last = count;
      }
    }
    return last;
  }

  /// Throws an [AppFailure] when it isn't the grades sheet, or its columns
  /// aren't where they are expected: marks must never land on another paper.
  static CompetitionSheet parse(List<int> bytes) {
    final Excel book;
    try {
      book = Excel.decodeBytes(bytes);
    } catch (_) {
      throw _notTheSheet;
    }
    final lines = book.tables['الدرجات']?.rows ?? const <List<Data?>>[];
    if (lines.length < 2) throw _notTheSheet;

    final header = [for (final cell in lines[1]) _text(cell)];
    final nameAt = header.indexOf('الاسم');
    final classAt = header.indexOf('الفصل');
    if (nameAt < 0 || classAt < 0) throw _notTheSheet;

    // Each stage: its name over its first paper, its papers, then its total
    // and its level. The whole year's columns end them.
    final stages = <SheetStage>[];
    final columns = <(int, int, int)>[]; // column, stage, paper
    String? open;
    var papers = <SheetPaper>[];
    for (var c = classAt + 1; c < header.length; c++) {
      final title = header[c];
      if (title.startsWith('المجموع')) break;
      if (title.startsWith('مجموع')) {
        final outOf = RegExp(r'من\s*(\d+)').firstMatch(title)?.group(1);
        if (open == null || '${papers.length * 10}' != outOf) {
          throw _notTheSheet;
        }
        stages.add(SheetStage(open, papers));
        open = null;
        papers = [];
        continue;
      }
      if (title.startsWith('مستوى') && open == null) continue;
      open ??= c < lines[0].length ? _text(lines[0][c]) : '';
      if (title.isEmpty || open.isEmpty) throw _notTheSheet;
      columns.add((c, stages.length, papers.length));
      papers.add(
          SheetPaper(title.startsWith(RegExp(r'\d')) ? 'لوقا $title' : title));
    }
    if (open != null || stages.isEmpty) throw _notTheSheet;

    final rows = <SheetRow>[];
    final bad = <SheetBadCell>[];
    for (final (i, line) in lines.indexed.skip(2)) {
      String at(int c) => c < line.length ? _text(line[c]) : '';
      final name = at(nameAt);
      if (name.isEmpty) continue;
      final marks = <(int, int), int>{};
      for (final (c, stage, paper) in columns) {
        final text = at(c);
        if (text.isEmpty) continue;
        final mark = int.tryParse(text);
        final of = stages[stage].papers[paper];
        if (mark == null || mark < 0 || mark > of.maxMark) {
          bad.add(SheetBadCell(
              row: i + 1, name: name, paper: of.title, text: text));
        } else {
          marks[(stage, paper)] = mark;
        }
      }
      rows.add(SheetRow(
          row: i + 1, name: name, className: at(classAt), marks: marks));
    }
    return CompetitionSheet(
      stages: stages,
      rows: rows,
      bad: bad,
      levels: _levels(book.tables['المستويات']),
    );
  }

  static AppFailure get _notTheSheet =>
      AppFailure(AppStrings.competitionSheetWrong);

  static String _text(Data? cell) => switch (cell?.value) {
        null => '',
        FormulaCellValue(:final formula) => '=$formula',
        // Whole numbers come as 9.0.
        DoubleCellValue(:final value) when value == value.roundToDouble() =>
          '${value.toInt()}',
        final value => '$value'.trim(),
      };

  /// The usual levels when the tab isn't there or isn't in order.
  static CompetitionLevels _levels(Sheet? tab) {
    final found = <String, int>{};
    for (final line in tab?.rows ?? const <List<Data?>>[]) {
      if (line.length < 2) continue;
      final from = double.tryParse(_text(line[1]));
      if (from != null) found[_text(line[0])] = (from * 100).round();
    }
    final first = found['مستوى اول'];
    final second = found['مستوى تانى'];
    final third = found['مستوى تالت'];
    if (first == null || second == null || third == null) {
      return const CompetitionLevels();
    }
    final inOrder =
        100 >= first && first > second && second > third && third >= 1;
    return inOrder
        ? CompetitionLevels(firstPct: first, secondPct: second, thirdPct: third)
        : const CompetitionLevels();
  }
}

/// A child of the sheet and who they are in the app.
class SheetMatch {
  SheetMatch(this.row, {this.childId, this.suggestions = const []})
      : exact = childId != null;

  final SheetRow row;

  /// Found by the same name in the same class, so nobody had to choose.
  final bool exact;

  /// Who it may be, the closest first. Only the person chooses.
  final List<BoardChild> suggestions;

  String? childId;
  bool skipped = false;
}

/// «3 إبتدائى أولاد» and «3 ولاد» are one class.
String sheetClassKey(String name) {
  final grade = RegExp(r'\d').firstMatch(name)?.group(0);
  final who = name.contains('بنات')
      ? 'بنات'
      : name.contains('ولاد')
          ? 'ولاد'
          : null;
  return grade == null || who == null ? ArabicSort.key(name) : '$grade $who';
}

/// Links each line to the one child of that name in that class. Two lines or
/// two children of one name in a class are left for the person to tell apart.
List<SheetMatch> matchSheet(CompetitionSheet sheet, List<BoardChild> children) {
  final inClass = <String, List<BoardChild>>{};
  final inApp = <(String, String), List<BoardChild>>{};
  for (final c in children) {
    final of = sheetClassKey(c.className);
    (inClass[of] ??= []).add(c);
    (inApp[(of, ArabicSort.key(c.name))] ??= []).add(c);
  }
  (String, String) keyOf(SheetRow r) =>
      (sheetClassKey(r.className), ArabicSort.key(r.name));
  final lines = <(String, String), int>{};
  for (final r in sheet.rows) {
    lines[keyOf(r)] = (lines[keyOf(r)] ?? 0) + 1;
  }

  return [
    for (final r in sheet.rows)
      if (inApp[keyOf(r)] case [final only] when lines[keyOf(r)] == 1)
        SheetMatch(r, childId: only.id)
      else
        SheetMatch(r, suggestions: [
          ..._closest(r, inClass[keyOf(r).$1] ?? const []),
          for (final c in children)
            if (sheetClassKey(c.className) != keyOf(r).$1 &&
                ArabicSort.key(c.name) == keyOf(r).$2)
              c,
        ]),
  ];
}

/// The children sharing the first name, the most names in common first.
List<BoardChild> _closest(SheetRow row, List<BoardChild> children) {
  final names = ArabicSort.key(row.name).split(' ');
  int common(BoardChild c) {
    final other = ArabicSort.key(c.name).split(' ');
    var n = 0;
    while (n < names.length && n < other.length && names[n] == other[n]) {
      n++;
    }
    return n;
  }

  final scored = [
    for (final (i, c) in children.indexed) (common(c), i, c),
  ]
    ..removeWhere((s) => s.$1 == 0)
    ..sort(
        (a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : a.$2.compareTo(b.$2));
  return [for (final s in scored) s.$3];
}

/// Every line linked or skipped, and no child linked twice.
bool sheetReady(List<SheetMatch> matches) {
  final linked = [
    for (final m in matches)
      if (!m.skipped) m.childId,
  ];
  return !linked.contains(null) && linked.toSet().length == linked.length;
}
