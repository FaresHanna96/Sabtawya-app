import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/repositories/badge_repository.dart';
import 'package:sabtawya/features/children/child_attendance_log.dart';

void main() {
  final today = DateTime(2026, 11, 30);
  final saved = DateTime(2026, 11, 7);
  final unsaved = DateTime(2026, 11, 21);

  test('a saved Saturday with no line is absent; an unsaved one is not', () {
    final months = LogMonth.build(
      history: const [],
      sessionDates: [saved, unsaved],
      savedDates: {saved},
      today: today,
    );
    final totals = LogTotals.of(months);
    expect(totals.held, 1);
    expect(totals.attended, 0);
    expect(months.single.notRecorded, 1);
  });

  test('a saved no-lesson Saturday counts for nothing', () {
    final months = LogMonth.build(
      history: const [],
      sessionDates: const [],
      breakDates: {saved},
      savedDates: {saved},
      today: today,
    );
    expect(months, isEmpty);
  });

  test('badges that cannot be read are reported, not silently dropped', () async {
    final bonus = await BadgeBonus.load(yearId: 'y', classIds: ['c']);
    expect(bonus.failed, isTrue);
    expect(BadgeBonus.none.failed, isFalse);
  });

  test('the help text follows the year\'s points', () {
    expect(AppStrings.practicePoints(), contains('5 طايو على كل ممارسة'));
    final mixed = AppStrings.practicePoints(
        sundaySchool: 10, vespers: 3, mass: 4, confession: 2);
    expect(mixed, contains('مدارس الأحد 10'));
    expect(AppStrings.levelsHint(mixed), contains(mixed));
    expect(AppStrings.rankingPointsNote(mixed), contains(mixed));
  });
}
