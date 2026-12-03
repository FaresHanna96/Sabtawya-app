import '../../core/utils/app_failure.dart';
import '../../data/models/attendance.dart';
import '../../data/models/child.dart';
import '../../data/models/parsers.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../data/supabase/db.dart';
import '../children/missing_info.dart';
import 'certificate.dart';

/// One title won by one child, proposed by `year_end_awards` or saved.
class YearAward {
  const YearAward({
    required this.childId,
    required this.childName,
    required this.className,
    required this.title,
    required this.points,
  });

  final String childId;
  final String childName;
  final String className;
  final String title;
  final int points;

  String get key => '$childId|$title';

  factory YearAward.fromMap(Map<String, dynamic> map) => YearAward(
        childId: asText(map['child_id']),
        childName: asText(map['child_name']),
        className: asText(map['class_name']),
        title: asText(map['title']),
        points: asInt(map['points']),
      );

  Certificate certificate(String yearName) => Certificate(
        childName: childName,
        className: className,
        yearName: yearName,
        title: title,
      );
}

/// A servant and the class they would serve after the promotion if nothing is
/// changed; null = no class.
class YearServant {
  const YearServant({required this.id, required this.name, this.className});

  final String id;
  final String name;
  final String? className;
}

/// Everything the wizard's steps show, read once when it opens.
class YearEndData {
  const YearEndData({
    required this.year,
    required this.plan,
    required this.awards,
    required this.servants,
    required this.classNames,
    this.untaken = 0,
    this.pendingPreps = 0,
    this.missingInfo = 0,
    this.classesWithoutServants = const [],
  });

  final AttendanceYear year;
  final PromotionPlan plan;
  final List<YearAward> awards;
  final List<YearServant> servants;

  /// The classes there will be after the promotion.
  final List<String> classNames;
  final int untaken;
  final int pendingPreps;
  final int missingInfo;
  final List<String> classesWithoutServants;
}

/// Whether [today] is past the year's last day, so it can be closed.
bool yearHasEnded(AttendanceYear year, DateTime today) {
  final end = year.endDate;
  return DateTime(today.year, today.month, today.day)
      .isAfter(DateTime(end.year, end.month, end.day));
}

/// The first day «اقفل السنة» works.
DateTime closableFrom(AttendanceYear year) => DateTime(
    year.endDate.year, year.endDate.month, year.endDate.day + 1);

/// Whether «قفل السنة» is offered: from a month before the year's end.
bool yearEndIsNear(AttendanceYear year, DateTime today) {
  final end = year.endDate;
  return !today.isBefore(DateTime(end.year, end.month - 1, end.day));
}

/// The reads and the one write behind «قفل السنة».
class YearEndRepository {
  const YearEndRepository();

  /// Throws when there is no current year, or it was already closed.
  Future<YearEndData> load() async {
    final year = await const AttendanceRepository().currentYear();
    if (year == null) throw AppFailure('مفيش سنة حالية');
    try {
      // The preview first: it is what refuses a year already closed.
      final preview = await Db.client.rpc<dynamic>('close_year',
          params: <String, dynamic>{'p_dry_run': true});
      final plan =
          PromotionPlan.fromMap((preview as Map).cast<String, dynamic>());

      final check = (await Db.client.rpc<dynamic>('year_end_check',
          params: <String, dynamic>{'p_year': year.id}) as Map)
          .cast<String, dynamic>();
      final awards = rows(await Db.client.rpc<dynamic>('year_end_awards',
              params: <String, dynamic>{'p_year': year.id}))
          .map(YearAward.fromMap)
          .toList();

      const classes = ClassRepository();
      final (active, assignments, profiles, List<Child> children) = await (
        classes.list(),
        classes.allAssignments(),
        const ServantRepository().servants(includeInactive: false),
        const ChildRepository().all(),
      ).wait;

      // Where each class ends up; an archived one leaves its servants without.
      final renamed = {for (final m in plan.moves) m.from: m.to};
      final archived = {for (final a in plan.archived) a.from};
      String? after(String? name) => name == null || archived.contains(name)
          ? null
          : renamed[name] ?? name;
      final classOfServant = {
        for (final a in assignments) a.servantId: a.className,
      };
      final names = <String>{
        for (final c in active)
          if (!archived.contains(c.name)) renamed[c.name] ?? c.name,
        ...plan.created,
      }.toList()
        ..sort();

      return YearEndData(
        year: year,
        plan: plan,
        awards: awards,
        classNames: names,
        servants: [
          for (final p in profiles)
            if (classOfServant.containsKey(p.id))
              YearServant(
                id: p.id,
                name: p.fullName,
                className: after(classOfServant[p.id]),
              )
            else
              YearServant(id: p.id, name: p.fullName),
        ],
        untaken: asInt(check['untaken']),
        pendingPreps: asInt(check['pendingPreps']),
        missingInfo: MissingInfo.filter(children, null).length,
        classesWithoutServants: [
          for (final c in (check['classesWithoutServants'] as List? ?? []))
            '$c',
        ],
      );
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// [servantMoves] holds only the servants whose class was changed by hand.
  Future<void> close({
    required Map<String, dynamic> newYear,
    required Map<String, String?> servantMoves,
    required List<YearAward> awards,
  }) async {
    try {
      await Db.client.rpc<dynamic>('close_year', params: <String, dynamic>{
        'p_new_year': newYear,
        'p_servant_moves': [
          for (final m in servantMoves.entries)
            {'servantId': m.key, 'className': m.value},
        ],
        'p_awards': [
          for (final a in awards) {'childId': a.childId, 'title': a.title},
        ],
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// The awards of every closed year, newest year first.
  Future<List<(String yearName, List<YearAward>)>> savedAwards() async {
    try {
      final data = await allRows((from, to) => Db.from('year_awards')
          .select('*, attendance_years(name, start_date)')
          .order('year_id')
          .order('child_id')
          .order('title')
          .range(from, to));
      final byYear = <String, List<Map<String, dynamic>>>{};
      for (final row in data) {
        byYear.putIfAbsent(asText(row['year_id']), () => []).add(row);
      }
      String started(List<Map<String, dynamic>> r) =>
          asText((r.first['attendance_years'] as Map)['start_date']);
      final years = byYear.values.toList()
        ..sort((a, b) => started(b).compareTo(started(a)));
      return [
        for (final r in years)
          (
            asText((r.first['attendance_years'] as Map)['name']),
            r.map(YearAward.fromMap).toList()
              ..sort((a, b) => a.className.compareTo(b.className)),
          ),
      ];
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
