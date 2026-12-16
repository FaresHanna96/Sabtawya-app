// The celebration PowerPoint: who earned a level, level by level, class by
// class.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/services/celebration_slides.dart';
import 'package:sabtawya/data/services/competition_board.dart';

import 'support/pptx_reader.dart';

final _year = DateTime(2026);

/// Each child's marks out of 10 in the first stage and in the second.
CompetitionBoard _board(
        List<(String name, String className, int? first, int? second)>
            children) =>
    CompetitionBoard(
      stages: [
        for (final (i, name) in ['المرحلة الأولى', 'المرحلة التانية'].indexed)
          CompetitionStage(
              id: 's${i + 1}',
              yearId: 'y',
              groupId: 'g',
              name: name,
              position: i),
      ],
      papers: [
        for (var i = 1; i <= 2; i++)
          Competition(
            id: 'p$i',
            title: 'لوقا $i',
            weekDate: DateTime(2026, 10, 3 + 7 * i),
            maxMark: 10,
            createdBy: 'u',
            createdAt: _year,
            stageId: 's$i',
          ),
      ],
      children: [
        for (final (name, className, _, _) in children)
          BoardChild(
            id: name,
            name: name,
            classId: className,
            className: className,
            gender: Gender.boy,
          ),
      ],
      marks: [
        for (final (name, _, first, second) in children)
          for (final (paper, mark) in [('p1', first), ('p2', second)])
            if (mark != null)
              CompetitionMark(
                id: '$paper$name',
                competitionId: paper,
                childId: name,
                mark: mark,
                markedBy: 'u',
                markedAt: _year,
              ),
      ],
    );

List<List<String>> _made(CompetitionBoard board,
        {Set<String> stageIds = const {}, List<String>? papers}) =>
    PptxReader(CelebrationSlides.build(
      board,
      competition: 'إنجيل لوقا',
      year: '2026 - 2027',
      stageIds: stageIds,
      papers: papers == null
          ? null
          : [
              for (final p in board.papersOf(null))
                if (papers.contains(p.id)) p,
            ],
    )!)
        .words;

void main() {
  test('several stages are celebrated together', () {
    final slides = _made(
        _board([
          ('أبانوب', '3 ولاد', 10, 10),
          ('بيشوي', '3 ولاد', 10, 0),
        ]),
        stageIds: {'s1', 's2'});
    expect(slides.first,
        contains('المرحلة الأولى والمرحلة التانية • 2026 - 2027'));
    expect(slides[2], contains('أبانوب'));
    expect(slides[2], isNot(contains('بيشوي')));
  });

  test('picked papers alone decide who is celebrated', () {
    final board = _board([
      ('أبانوب', '3 ولاد', 10, 0),
      ('بيشوي', '3 ولاد', 0, 10),
    ]);
    final one = _made(board, papers: ['p2']);
    expect(one.first, contains('لوقا 2 • 2026 - 2027'));
    expect(one.expand((s) => s), contains('بيشوي'));
    expect(one.expand((s) => s), isNot(contains('أبانوب')));
    final both = _made(board, papers: ['p1', 'p2']);
    expect(both.first, contains('جزئين • 2026 - 2027'));
  });

  test('level by level from the top, and class by class inside each', () {
    final slides = _made(_board([
      ('أبانوب', '3 ولاد', 10, 10),
      ('بيشوي', '3 ولاد', 5, 6),
      ('كيرلس', '3 ولاد', 9, 9),
      ('مارينا', '3 بنات', 10, 9),
      ('يوستينا', '3 بنات', 1, 0),
    ]));
    expect(slides, hasLength(9));
    expect(slides.first,
        containsAll(['أبطال إنجيل لوقا', 'المسابقة كلها • 2026 - 2027']));
    expect(slides[1], containsAll(['مستوى اول', '3 أبطال']));
    expect(slides[2], containsAll(['3 ولاد', 'أبانوب', 'كيرلس']));
    expect(slides[2], isNot(contains('بيشوي')));
    expect(slides[3], containsAll(['3 بنات', 'مارينا']));
    expect(slides[4], containsAll(['مستوى تانى', 'بطل واحد']));
    expect(slides[5], containsAll(['3 ولاد', 'بيشوي']));
    expect(slides[6], contains('مستوى تالت'));
    expect(slides[7], containsAll(['3 بنات', 'يوستينا']));
    expect(slides.last, [AppStrings.celebrationEnd]);
  });

  test('one stage counts only its own marks, and says which it is', () {
    final board = _board([
      ('أبانوب', '3 ولاد', 10, 1),
      ('بيشوي', '3 ولاد', 1, 10),
    ]);
    final slides = _made(board, stageIds: {'s2'});
    expect(slides.first, contains('المرحلة التانية • 2026 - 2027'));
    expect(slides[1], contains('مستوى اول'));
    expect(slides[2], contains('بيشوي'));
    expect(slides[2], isNot(contains('أبانوب')));
  });

  test('who earned no level is left out, and a level nobody earned too', () {
    final slides = _made(_board([
      ('أبانوب', '3 ولاد', 10, 10),
      ('بيشوي', '3 ولاد', 0, 0),
      ('كيرلس', '4 ولاد', null, null),
    ]));
    expect(slides, hasLength(4));
    final words = slides.expand((s) => s);
    expect(words, isNot(contains('بيشوي')));
    expect(words, isNot(contains('كيرلس')));
    expect(words, isNot(contains('مستوى تانى')));
  });

  test('nothing to celebrate while nobody earned a level', () {
    final board = _board([('أبانوب', '3 ولاد', null, null)]);
    expect(CelebrationSlides.build(board, competition: 'لوقا', year: '2026'),
        isNull);
  });

  test('a big class goes on over more slides, everyone once', () {
    final names = [for (var i = 1; i <= 19; i++) 'بطل رقم $i'];
    final slides =
        _made(_board([for (final n in names) (n, '3 ولاد', 10, 10)]));
    final of = slides.sublist(2, slides.length - 1);
    expect(of, hasLength(4));
    for (final s in of) {
      expect(s, contains('3 ولاد'));
      expect(s.where(names.contains).length, inInclusiveRange(4, 5));
    }
    expect(of.expand((s) => s).where(names.contains), names);
  });

  test('each click brings in the next name', () {
    final names = [for (var i = 1; i <= 5; i++) 'بطل رقم $i'];
    final file = PptxReader(CelebrationSlides.build(
      _board([for (final n in names) (n, '3 ولاد', 10, 10)]),
      competition: 'إنجيل لوقا',
      year: '2026',
    )!);
    expect(file.stray, isEmpty);
    expect(file.comesIn(3), names);
    for (final still in [1, 2, 4]) {
      expect(file.slide(still), isNot(contains('<p:timing>')));
    }
  });

  test('signs in a name cannot break the file', () {
    final slides = _made(_board([('مينا <أ> & "ب"', '3 ولاد', 10, 10)]));
    expect(slides[2], contains('مينا &lt;أ&gt; &amp; &quot;ب&quot;'));
  });
}
