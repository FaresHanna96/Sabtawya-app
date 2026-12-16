// Reading the grades sheet and matching its names. Made-up names only.
import 'package:excel/excel.dart' show FormulaCellValue;
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/services/competition_board.dart';
import 'package:sabtawya/data/services/competition_sheet.dart';

import 'support/grades_sheet.dart';

BoardChild _child(String id, String name, [String className = '3 ولاد']) =>
    BoardChild(
      id: id,
      name: name,
      classId: className,
      className: className,
      gender: Gender.boy,
    );

const _boys3 = '3 إبتدائى أولاد';
const _girls3 = '3 إبتدائى بنات';

void main() {
  CompetitionSheet read(List<GradeLine> lines) =>
      CompetitionSheet.parse(gradesSheet(lines));

  Matcher refused() => throwsA(isA<AppFailure>()
      .having((e) => e.message, 'message', 'ده مش شيت الدرجات'));

  group('reading', () {
    test('the stages and their papers', () {
      final sheet = read(const []);
      expect(sheet.stages.map((s) => s.name), sheetStages.keys);
      expect(sheet.stages.map((s) => s.papers.length), [8, 7, 7, 8]);
      expect(sheet.stages[0].papers.map((p) => p.title), [
        'مقدمة', 'لوقا 1 - ج1', 'لوقا 1 - ج2', 'لوقا 2', //
        'لوقا 3', 'لوقا 4', 'لوقا 5', 'لوقا 6',
      ]);
      expect(sheet.stages.expand((s) => s.papers).map((p) => p.maxMark),
          everyElement(10));
      expect(sheet.markCount, 0);
      expect(sheet.gradedPapers, 0);
    });

    test('marks as a number, as 9.0 and as text; a blank is no mark', () {
      final sheet = read(const [
        GradeLine('مينا جورج', _boys3, [10, 9.0, '9', null, 0, ' ']),
        GradeLine('بيشوي سمير', _boys3,
            [null, null, null, null, null, null, null, null, 7]),
      ]);
      expect(sheet.rows, hasLength(2));
      expect(sheet.rows[0].name, 'مينا جورج');
      expect(sheet.rows[0].className, _boys3);
      expect(sheet.rows[0].row, 3);
      expect(
          sheet.rows[0].marks, {(0, 0): 10, (0, 1): 9, (0, 2): 9, (0, 4): 0});
      expect(sheet.rows[1].marks, {(1, 0): 7});
      expect(sheet.markCount, 5);
      expect(sheet.gradedPapers, 9);
      expect(sheet.bad, isEmpty);
    });

    test('a cell that is not a whole mark is listed and left out', () {
      final sheet = read(const [
        GradeLine('مينا جورج', _boys3,
            [9.5, 11, 'غ', FormulaCellValue('1+1'), -1, 8]),
      ]);
      expect(sheet.rows.single.marks, {(0, 5): 8});
      expect(sheet.bad.map((b) => (b.name, b.paper, b.text)), [
        ('مينا جورج', 'مقدمة', '9.5'),
        ('مينا جورج', 'لوقا 1 - ج1', '11'),
        ('مينا جورج', 'لوقا 1 - ج2', 'غ'),
        ('مينا جورج', 'لوقا 2', '=1+1'),
        ('مينا جورج', 'لوقا 3', '-1'),
      ]);
    });

    test('a line without a name is skipped, the ones after it are not', () {
      final sheet = read(const [
        GradeLine(null, _boys3),
        GradeLine('  ', _boys3),
        GradeLine('مينا جورج', _boys3, [5]),
      ]);
      expect(sheet.rows.single.row, 5);
    });

    test('the levels, and the usual ones when their tab is missing', () {
      final changed = CompetitionSheet.parse(
          gradesSheet(const [], levels: const [0.9, 0.6, 0.2])).levels;
      expect((changed.firstPct, changed.secondPct, changed.thirdPct),
          (90, 60, 20));
      for (final levels in [
        null,
        const [0.5, 0.5, 0.01]
      ]) {
        final usual =
            CompetitionSheet.parse(gradesSheet(const [], levels: levels))
                .levels;
        expect((usual.firstPct, usual.secondPct, usual.thirdPct), (85, 50, 1));
      }
    });

    test('anything else is refused', () {
      expect(() => CompetitionSheet.parse(const [1, 2, 3]), refused());
      expect(() => CompetitionSheet.parse(gradesSheet(const [], tab: 'App')),
          refused());
      // Not out of 10 each: the marks would count wrongly.
      expect(
          () => CompetitionSheet.parse(gradesSheet(const [], stageTotal: 70)),
          refused());
      expect(() => CompetitionSheet.parse(gradesSheet(const [], stages: {})),
          refused());
    });
  });

  group('matching', () {
    List<SheetMatch> match(List<GradeLine> lines, List<BoardChild> children) =>
        matchSheet(read(lines), children);

    test('the same name in the same class, however it is spelled', () {
      final matches = match(const [
        GradeLine('أبانوب  هاني', _boys3),
        GradeLine('مرثا فتحى', _girls3),
        GradeLine('نعمة عادل', _girls3),
      ], [
        _child('a', 'ابانوب هانى'),
        _child('b', 'مرثا فتحي', '3 بنات'),
        _child('c', 'نعمه عادل', '3 بنات'),
      ]);
      expect(matches.map((m) => m.childId), ['a', 'b', 'c']);
      expect(matches.map((m) => m.exact), everyElement(isTrue));
      expect(sheetReady(matches), isTrue);
    });

    test('another class or a longer name is offered, never chosen', () {
      final m = match(const [
        GradeLine('مينا جورج', _boys3),
      ], [
        _child('x', 'مينا سمير'),
        _child('y', 'مينا جورج فؤاد'),
        _child('z', 'بيشوي جورج'),
        _child('w', 'مينا جورج', '4 ولاد'),
        _child('v', 'مينا جورج فؤاد', '4 ولاد'),
      ]).single;
      expect(m.childId, isNull);
      expect(m.exact, isFalse);
      // The closest first, then the same name in another class.
      expect(m.suggestions.map((c) => c.id), ['y', 'x', 'w']);
    });

    test('two of one name in a class match nothing, in the sheet or the app',
        () {
      final inSheet = match(const [
        GradeLine('مينا جورج', _boys3),
        GradeLine('مينا جورج', _boys3),
      ], [
        _child('a', 'مينا جورج')
      ]);
      expect(inSheet.map((m) => m.childId), [null, null]);
      final inApp = match(const [
        GradeLine('مينا جورج', _boys3),
      ], [
        _child('a', 'مينا جورج'),
        _child('b', 'مينا جورج'),
      ]);
      expect(inApp.single.childId, isNull);
      expect(inApp.single.suggestions.map((c) => c.id), ['a', 'b']);
    });

    test('ready once every name is linked or skipped, each child once', () {
      final matches = match(const [
        GradeLine('مينا جورج', _boys3),
        GradeLine('مينا سمير', _boys3),
      ], [
        _child('a', 'مينا جورج')
      ]);
      expect(sheetReady(matches), isFalse);
      matches[1].childId = 'a';
      expect(sheetReady(matches), isFalse);
      matches[1]
        ..childId = null
        ..skipped = true;
      expect(sheetReady(matches), isTrue);
    });
  });
}
