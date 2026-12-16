import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/services/competition_dates.dart';

DateTime _d(int month, int day, [int year = 2026]) =>
    DateTime(year, month, day);

DatedPaper _p(String key, [DateTime? date, bool marks = false]) =>
    DatedPaper(key: key, date: date, hasMarks: marks);

void main() {
  const free = CompetitionDates({});
  final first = _d(10, 24);

  group('laying papers out', () {
    final eight = [for (var i = 1; i <= 8; i++) _p('$i')];

    test('one each Saturday', () {
      expect(free.layOut(eight, first: first)!.values, [
        _d(10, 24), _d(10, 31), _d(11, 7), _d(11, 14), //
        _d(11, 21), _d(11, 28), _d(12, 5), _d(12, 12),
      ]);
    });

    test('a break is skipped', () {
      final dates =
          CompetitionDates({_d(11, 14)}).layOut(eight, first: first)!;
      expect(dates.values, isNot(contains(_d(11, 14))));
      expect(dates['8'], _d(12, 19));
    });

    test('a new paper pushes only what it lands on', () {
      expect(
        free.layOut([
          _p('1', _d(10, 24), true),
          _p('new'),
          _p('2', _d(10, 31)),
          _p('3', _d(11, 21)),
        ], first: first),
        {
          '1': _d(10, 24),
          'new': _d(10, 31),
          '2': _d(11, 7),
          '3': _d(11, 21),
        },
      );
    });

    test('a paper gone leaves the others where they were', () {
      expect(
        free.layOut([_p('1', _d(10, 24)), _p('3', _d(11, 7))], first: first),
        {'1': _d(10, 24), '3': _d(11, 7)},
      );
    });

    test('two papers swapped swap their dates', () {
      expect(
        free.layOut([
          _p('1', _d(10, 24), true),
          _p('3', _d(11, 7)),
          _p('2', _d(10, 31)),
          _p('4', _d(11, 14)),
        ], first: first),
        {
          '1': _d(10, 24),
          '3': _d(10, 31),
          '2': _d(11, 7),
          '4': _d(11, 14),
        },
      );
    });

    test('no room before a paper that has marks', () {
      expect(
        free.layOut([
          _p('1', _d(10, 24), true),
          _p('new'),
          _p('2', _d(10, 31), true),
        ], first: first),
        isNull,
      );
    });

    test('a paper with marks stays even on a Saturday that became a break', () {
      expect(
        CompetitionDates({_d(10, 24)})
            .layOut([_p('1', _d(10, 24), true), _p('2')], first: first),
        {'1': _d(10, 24), '2': _d(10, 31)},
      );
    });

    test('a new paper is not put on a Saturday already gone', () {
      expect(
        free.layOut([_p('1', _d(10, 24), true), _p('new')],
            first: first, notBefore: _d(12, 16)),
        {'1': _d(10, 24), 'new': _d(12, 19)},
      );
    });

    test('an old paper on another day moves to its Saturday', () {
      expect(
        free.layOut([_p('1', _d(10, 22)), _p('2', _d(10, 31))], first: first),
        {'1': _d(10, 24), '2': _d(10, 31)},
      );
    });

    test('a new first Saturday starts everything again', () {
      expect(
        free.layOut([_p('1', _d(10, 24)), _p('2', _d(11, 21))],
            first: _d(11, 7), restart: true),
        {'1': _d(11, 7), '2': _d(11, 14)},
      );
    });
  });

  group('moving by a week', () {
    final papers = [
      _p('6', _d(12, 12), true),
      _p('7', _d(12, 19)),
      _p('8', _d(12, 26)),
      _p('9', _d(1, 9, 2027)),
    ];
    Iterable<DatedPaper> moved(Map<String, DateTime> dates) => [
          for (final p in papers) _p(p.key, dates[p.key] ?? p.date, p.hasMarks),
        ];

    test('the paper and every later one move, the earlier stay', () {
      expect(free.postpone(papers, '7'), {
        '7': _d(12, 26),
        '8': _d(1, 2, 2027),
        '9': _d(1, 16, 2027),
      });
    });

    test('a break is skipped and no two share a date', () {
      final dates = CompetitionDates({_d(12, 26)}).postpone(
          [_p('7', _d(12, 19)), _p('8', _d(1, 2, 2027))], '7');
      expect(dates, {'7': _d(1, 2, 2027), '8': _d(1, 9, 2027)});
    });

    test('bringing back undoes it', () {
      final back = free.advance(moved(free.postpone(papers, '7')!).toList(), '7');
      expect(back, {
        '7': _d(12, 19),
        '8': _d(12, 26),
        '9': _d(1, 9, 2027),
      });
    });

    test('no bringing back onto a paper already there', () {
      expect(free.advance(papers, '7'), isNull);
    });

    test('a paper with marks is never moved', () {
      expect(
        free.postpone(
            [_p('7', _d(12, 19)), _p('8', _d(12, 26), true)], '7'),
        isNull,
      );
      expect(free.postpone(papers, '6'), isNull);
    });
  });

  group('the first Saturday of a sheet', () {
    test('the last graded paper falls on the last Saturday', () {
      expect(free.firstFor(8, _d(12, 15)), _d(10, 24));
      expect(free.firstFor(8, _d(12, 12)), _d(10, 24));
    });

    test('breaks push it back', () {
      expect(CompetitionDates({_d(11, 14)}).firstFor(8, _d(12, 15)),
          _d(10, 17));
    });

    test('nothing graded yet: the coming Saturday', () {
      expect(free.firstFor(0, _d(12, 15)), _d(12, 19));
    });
  });
}
