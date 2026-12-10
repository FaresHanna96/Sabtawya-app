import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/utils/ranking.dart';
import 'package:sabtawya/data/models/badges.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/reports.dart';
import 'package:sabtawya/data/services/excel_service.dart';

LeaderboardRow _row(String id, int points) => LeaderboardRow(
      childId: id,
      childName: 'مخدوم $id',
      attendancePoints: points,
      badgesEarned: 0,
      gamePoints: points,
    );

ChildYearReport _report(String id, int points, int attended) => ChildYearReport(
      childId: id,
      childName: id,
      gender: Gender.boy,
      classId: 'c',
      className: 'فصل',
      yearId: 'y',
      sessionsTotal: 4,
      sessionsAttended: attended,
      points: points,
      maxPoints: 80,
      percentage: attended * 25,
      childIsActive: true,
    );

/// The rank column of [sheet] (the first otherwise), by the name in [nameColumn].
Map<String, String> _ranks(List<int> bytes, int nameColumn, {String? sheet}) =>
    {
      for (final r in (sheet == null
              ? Excel.decodeBytes(bytes).tables.values.first
              : Excel.decodeBytes(bytes).tables[sheet]!)
          .rows
          .skipWhile((r) => r[0]?.value?.toString() != AppStrings.rank)
          .skip(1))
        r[nameColumn]!.value.toString(): r[0]!.value.toString(),
    };

void main() {
  group('compareStanding', () {
    test('more طايو first', () {
      expect(compareStanding(50, 25, 40, 100), isNegative);
    });
    test('equal طايو: higher attendance % first', () {
      expect(compareStanding(50, 50, 50, 75), isPositive);
    });
    test('equal in both: no order between them', () {
      expect(compareStanding(50, 75, 50, 75), 0);
    });
  });

  test('sharedPlaces: equals share a place and the next one is skipped', () {
    expect(sharedPlaces<int>([9, 7, 7, 5], (a, b) => a == b), [1, 2, 2, 4]);
    expect(sharedPlaces<int>(const [], (a, b) => a == b), isEmpty);
  });

  group('ترتيب الفصل', () {
    final rows = LeaderboardRow.ranked(
      [_row('a', 75), _row('b', 75), _row('c', 75), _row('d', 90)],
      [
        _report('a', 75, 2),
        _report('b', 75, 3),
        _report('c', 75, 3),
        _report('d', 90, 1),
      ],
    );

    test('طايو first, then attendance %', () {
      expect(rows.first.childId, 'd');
      expect(rows.last.childId, 'a');
    });

    test('only children equal in both share a place', () {
      expect(LeaderboardRow.rankOf(rows, 'd'), 1);
      expect(LeaderboardRow.rankOf(rows, 'b'), 2);
      expect(LeaderboardRow.rankOf(rows, 'c'), 2);
      expect(LeaderboardRow.rankOf(rows, 'a'), 4);
    });

    test('a child with no attendance report counts as 0%', () {
      final some = LeaderboardRow.ranked(
        [_row('x', 10), _row('y', 10)],
        [_report('y', 10, 1)],
      );
      expect(some.map((r) => r.childId), ['y', 'x']);
      expect(LeaderboardRow.rankOf(some, 'x'), 2);
    });
  });

  group('exports share places the same way', () {
    test('the reports screen children tab: together, then by class', () {
      ChildScoreRow row(String cls, String name, int attended) => ChildScoreRow(
            className: cls,
            childName: name,
            attended: attended,
            total: 4,
            points: 50,
          );
      final bytes = ExcelService.childScoresWorkbook([
        row('1 ولاد', 'أ', 3),
        row('1 ولاد', 'ب', 3),
        row('1 ولاد', 'ج', 1),
        row('2 ولاد', 'د', 1),
      ]);
      expect(_ranks(bytes, 2), {'أ': '1', 'ب': '1', 'ج': '3', 'د': '3'});
      expect(_ranks(bytes, 2, sheet: '2 ولاد'), {'د': '1'});
    });

    test('the yearly export', () {
      final bytes = ExcelService.yearlyWorkbook([
        _report('أ', 50, 1),
        _report('ب', 50, 3),
        _report('ج', 50, 3),
      ]);
      expect(_ranks(bytes, 2), {'ب': '1', 'ج': '1', 'أ': '3'});
    });
  });
}
