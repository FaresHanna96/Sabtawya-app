// The celebration PowerPoint: who earned a level, level by level, class by
// class.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/services/celebration_slides.dart';
import 'package:sabtawya/data/services/competition_board.dart';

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

/// The words of every slide, in the order they are shown.
List<List<String>> _slides(List<int> bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  String read(String path) =>
      utf8.decode(zip.findFile(path)!.content as List<int>);
  final links = {
    for (final m in RegExp(r'Id="([^"]+)"[^>]*Target="(slides/[^"]+)"')
        .allMatches(read('ppt/_rels/presentation.xml.rels')))
      m[1]!: m[2]!,
  };
  return [
    for (final m in RegExp(r'<p:sldId [^>]*r:id="([^"]+)"')
        .allMatches(read('ppt/presentation.xml')))
      [
        for (final t in RegExp('<a:t>([^<]*)</a:t>')
            .allMatches(read('ppt/${links[m[1]]}')))
          t[1]!,
      ],
  ];
}

List<List<String>> _made(CompetitionBoard board, {String? stageId}) =>
    _slides(CelebrationSlides.build(
      board,
      competition: 'إنجيل لوقا',
      year: '2026 - 2027',
      stageId: stageId,
    )!);

void main() {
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
    expect(slides.last, contains(AppStrings.celebrationEnd));
  });

  test('one stage counts only its own marks, and says which it is', () {
    final board = _board([
      ('أبانوب', '3 ولاد', 10, 1),
      ('بيشوي', '3 ولاد', 1, 10),
    ]);
    final slides = _made(board, stageId: 's2');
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
    expect(of, hasLength(3));
    for (final s in of) {
      expect(s, contains('3 ولاد'));
      expect(s.where(names.contains).length, inInclusiveRange(6, 7));
    }
    expect(of.expand((s) => s).where(names.contains), names);
  });

  test('signs in a name cannot break the file', () {
    final slides = _made(_board([('مينا <أ> & "ب"', '3 ولاد', 10, 10)]));
    expect(slides[2], contains('مينا &lt;أ&gt; &amp; &quot;ب&quot;'));
  });
}
