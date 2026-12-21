import 'dart:async';

import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/arabic_sort.dart';
import '../models/attendance.dart';
import '../models/child.dart';
import '../models/competition.dart';
import '../models/competition_setup.dart';
import '../models/parsers.dart';
import '../services/competition_board.dart';
import '../services/competition_import.dart' show ImportMark;
import '../services/competition_planner.dart';
import '../supabase/db.dart';

class CompetitionRepository {
  const CompetitionRepository();

  Future<List<Competition>> listCompetitions() async {
    try {
      final data = await Db.from(Db.tCompetitions)
          .select()
          .order('week_date', ascending: false);
      return rows(data).map(Competition.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> deleteCompetition(String id) async {
    try {
      await Db.from(Db.tCompetitions).delete().eq('id', id);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Returns rows with child info joined: {id, full_name, class_id, mark?}
  Future<List<Map<String, dynamic>>> childrenWithMarks(
      String competitionId) async {
    try {
      // Fetch all children the caller may see (RLS limits to assigned classes for servants)
      final childrenData = await allRows((from, to) => Db.from(Db.tChildren)
          .select('id, full_name, class_id')
          .eq('is_active', true)
          .order('id')
          .range(from, to));

      // Fetch existing marks for this competition
      final marksData = await allRows((from, to) =>
          Db.from(Db.tCompetitionMarks)
              // competition_id: a change made offline finds its kept row by it.
              .select('competition_id, child_id, mark, id')
              .eq('competition_id', competitionId)
              .order('id')
              .range(from, to));

      final marksByChild = <String, Map<String, dynamic>>{
        for (final m in marksData) m['child_id'] as String: m,
      };

      final children = childrenData
        ..sort((a, b) => ArabicSort.compare(
            a['full_name'].toString(), b['full_name'].toString()));

      return children.map((child) {
        final existing = marksByChild[child['id'] as String];
        return {
          ...child,
          'mark': existing?['mark'],
          'mark_id': existing?['id'],
        };
      }).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Saves only what changed on one paper: the [changed] marks together, then
  /// the [removed] ones together. Children in neither are not sent, so a mark
  /// someone else saved meanwhile stays.
  Future<void> saveMarks(
    String competitionId, {
    required Map<String, int> changed,
    required Set<String> removed,
  }) async {
    try {
      if (changed.isNotEmpty) {
        final userId = Db.userId;
        if (userId == null) throw AppFailure('ما قدرناش نتأكد من هويتك');
        final now = DateTime.now().toUtc().toIso8601String();
        await Db.from(Db.tCompetitionMarks).upsert(
          [
            for (final e in changed.entries)
              {
                'competition_id': competitionId,
                'child_id': e.key,
                'mark': e.value,
                'marked_by': userId,
                'marked_at': now,
              },
          ],
          onConflict: 'competition_id,child_id',
        );
      }
      if (removed.isNotEmpty) {
        await Db.from(Db.tCompetitionMarks)
            .delete()
            .eq('competition_id', competitionId)
            .inFilter('child_id', removed.toList());
      }
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// One year's competitions, marks and children, for every competitions page.
  ///
  /// This year: the active children under today's class. A past year: those
  /// who have marks, active or not, under the class the marks were entered in.
  ///
  /// [classIds]: only children who are in these classes today; null is all.
  /// Whoever is given some classes reads only their marks, so the server says
  /// which papers were held.
  Future<YearCompetitions> year(AttendanceYear year,
      {Set<String>? classIds}) async {
    try {
      final (papersData, stagesData, groupsData, childrenData) = await (
        Db.from(Db.tCompetitions)
            .select(classIds == null ? '*' : '*, has_marks')
            .eq('year_id', year.id)
            .order('week_date', ascending: true),
        Db.from(Db.tCompetitionStages).select().eq('year_id', year.id),
        Db.from(Db.tCompetitionGroups).select().eq('year_id', year.id),
        allRows((from, to) {
          final query = Db.from(Db.tChildren).select(
              'id, full_name, gender, class_id, classes(name, sort_order)');
          return (year.isCurrent ? query.eq('is_active', true) : query)
              .order('id')
              .range(from, to);
        }),
      ).wait;
      final papers = rows(papersData).map(Competition.fromMap).toList();
      final marks = await marksFor([for (final p in papers) p.id]);

      // Papers come by date, so the class of the latest one stays.
      final marksOf = <String, List<CompetitionMark>>{};
      for (final m in marks) {
        (marksOf[m.competitionId] ??= []).add(m);
      }
      final markedIn = <String, String?>{};
      for (final m in papers.expand((p) => marksOf[p.id] ?? const [])) {
        markedIn[m.childId] = m.className ?? markedIn[m.childId];
      }
      final children = <(int, BoardChild)>[];
      for (final c in childrenData) {
        final id = asText(c['id']);
        if (classIds != null && !classIds.contains(asText(c['class_id']))) {
          continue;
        }
        if (!year.isCurrent && !markedIn.containsKey(id)) continue;
        final schoolClass = c['classes'] as Map<String, dynamic>? ?? const {};
        final then = year.isCurrent ? null : markedIn[id];
        children.add((
          asInt(schoolClass['sort_order']),
          BoardChild(
            id: id,
            name: asText(c['full_name']),
            classId: then ?? asText(c['class_id']),
            className: then ?? asText(schoolClass['name']),
            gender: Gender.fromWire(c['gender']),
          ),
        ));
      }
      children.sort((a, b) {
        final byOrder = year.isCurrent ? a.$1.compareTo(b.$1) : 0;
        if (byOrder != 0) return byOrder;
        final byClass = ArabicSort.compare(a.$2.className, b.$2.className);
        return byClass != 0
            ? byClass
            : ArabicSort.compare(a.$2.name, b.$2.name);
      });

      return YearCompetitions(
        groups: rows(groupsData).map(CompetitionGroup.fromMap).toList(),
        stages: rows(stagesData).map(CompetitionStage.fromMap).toList(),
        papers: papers,
        marks: marks,
        held: {
          for (final p in rows(papersData))
            if (p['has_marks'] == true) asText(p['id']),
        },
        children: [for (final c in children) c.$2],
      );
    } on ParallelWaitError catch (e) {
      // Several requests at once report together: show the first failure.
      final errors = e.errors as (
        AsyncError?,
        AsyncError?,
        AsyncError?,
        AsyncError?
      );
      throw AppFailure.from(
          (errors.$1 ?? errors.$2 ?? errors.$3 ?? errors.$4)!.error);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// The years that have papers, newest first, and always the current one.
  Future<List<AttendanceYear>> yearsWithPapers() async {
    try {
      final (papers, years) = await (
        Db.from(Db.tCompetitions).select('year_id'),
        Db.from(Db.tAttendanceYears)
            .select()
            .order('start_date', ascending: false),
      ).wait;
      final used = {for (final r in rows(papers)) asText(r['year_id'])};
      return [
        for (final y in rows(years).map(AttendanceYear.fromMap))
          if (y.isCurrent || used.contains(y.id)) y,
      ];
    } on ParallelWaitError catch (e) {
      final errors = e.errors as (AsyncError?, AsyncError?);
      throw AppFailure.from((errors.$1 ?? errors.$2)!.error);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// The year's competitions, ready to change and save.
  Future<CompetitionSetup> setup(String yearId) async {
    try {
      final data = await Db.client
          .rpc('competition_setup', params: {'p_year': yearId});
      return CompetitionSetup.fromMap(data as Map<String, dynamic>);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Saves the whole [setup]. Refused when someone else saved since it was
  /// read, so nobody's change is lost.
  Future<CompetitionSetup> saveSetup(
      String yearId, CompetitionSetup setup) async {
    try {
      final data = await Db.client.rpc('save_competition_setup', params: {
        'p_year': yearId,
        'p_version': setup.version,
        'p_setup': setup.toMap(),
      });
      return CompetitionSetup.fromMap(data as Map<String, dynamic>);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Deletes [group] as [setup] shows it. Refused when anything changed since,
  /// and for anyone but the admin when it has marks.
  Future<void> deleteGroup(CompetitionSetup setup, SetupGroup group) async {
    try {
      await Db.client.rpc('delete_competition_group', params: {
        'p_group': group.id,
        'p_version': setup.version,
        'p_marks': group.marks,
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Moves papers without marks, all in one request or none.
  Future<void> movePapers(
    String yearId,
    List<({String id, DateTime from, DateTime to})> moves,
  ) async {
    try {
      await Db.client.rpc('move_competitions', params: {
        'p_year': yearId,
        'p_moves': [
          for (final m in moves)
            {
              'id': m.id,
              'from': AppDateUtils.toIsoDate(m.from),
              'to': AppDateUtils.toIsoDate(m.to),
            },
        ],
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// The Saturdays no paper of this year can take: holidays and activities,
  /// and the papers of other years or outside the competitions. Without
  /// [outside], this year's papers outside the competitions are left out.
  Future<Set<DateTime>> blockedSaturdays(String yearId,
      {bool outside = true}) async {
    try {
      final (breaks, papers) = await (
        Db.from(Db.tLessonBreaks).select('break_date'),
        Db.from(Db.tCompetitions).select('week_date, year_id, stage_id'),
      ).wait;
      return {
        for (final b in rows(breaks))
          AppDateUtils.dateOnly(asDate(b['break_date'])),
        for (final p in rows(papers))
          if (p['year_id'] != yearId || (outside && p['stage_id'] == null))
            AppDateUtils.dateOnly(asDate(p['week_date'])),
      };
    } on ParallelWaitError catch (e) {
      final errors = e.errors as (AsyncError?, AsyncError?);
      throw AppFailure.from((errors.$1 ?? errors.$2)!.error);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Takes the grades sheet's marks in, with the new competition in [setup]
  /// (the one without an id) and deleting the old tests: all or nothing.
  /// Returns how many marks were added.
  Future<int> importMarks({
    required String yearId,
    required CompetitionSetup setup,
    required List<String> deleteIds,
    required List<ImportMark> marks,
  }) async {
    try {
      final data = await Db.client.rpc('import_competition_marks', params: {
        'p_year': yearId,
        'p_version': setup.version,
        'p_setup': setup.toMap(),
        'p_group': setup.groups.indexWhere((g) => g.id == null),
        'p_delete': deleteIds,
        'p_marks': [
          for (final m in marks)
            {
              'stage': m.stage,
              'paper': m.paper,
              'childId': m.childId,
              'mark': m.mark,
            },
        ],
      }) as Map<String, dynamic>;
      return asInt(data['added']);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// The year as it is now on the server, ready to change by the date rules.
  Future<CompetitionPlanner> planner(String yearId) async {
    final current = setup(yearId);
    final blocked = blockedSaturdays(yearId);
    await Future.wait([current, blocked]);
    return CompetitionPlanner(await current, await blocked);
  }

  /// Every mark of the given competitions, paged so more than 1000 rows work.
  /// «قفل المرحلة», or opening it again. The gift marks stay either way.
  Future<void> setStageClosed(String stageId, bool closed) async {
    try {
      await Db.client.rpc('set_competition_stage_closed',
          params: {'p_stage': stageId, 'p_closed': closed});
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Child → their marked gift, for one stage.
  Future<Map<String, StageGift>> stageGifts(String stageId) async {
    try {
      final data = await allRows((from, to) =>
          Db.from(Db.tCompetitionStageGifts)
              .select('child_id, stage_id, given_at, giver:profiles(full_name)')
              .eq('stage_id', stageId)
              .order('child_id')
              .range(from, to));
      return {
        for (final r in data) r['child_id'].toString(): StageGift.fromMap(r),
      };
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Marks the gift received. A mark someone else already made stays theirs.
  Future<void> markStageGift(String childId, String stageId) async {
    try {
      await Db.from(Db.tCompetitionStageGifts).upsert(
        <String, dynamic>{'child_id': childId, 'stage_id': stageId},
        onConflict: 'child_id,stage_id',
        ignoreDuplicates: true,
      );
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> unmarkStageGift(String childId, String stageId) async {
    try {
      await Db.from(Db.tCompetitionStageGifts)
          .delete()
          .eq('child_id', childId)
          .eq('stage_id', stageId);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<CompetitionMark>> marksFor(List<String> competitionIds) async {
    if (competitionIds.isEmpty) return const [];
    try {
      final result = <CompetitionMark>[];
      const page = 1000;
      for (var from = 0;; from += page) {
        final data = await Db.from(Db.tCompetitionMarks)
            .select()
            .inFilter('competition_id', competitionIds)
            .order('id')
            .range(from, from + page - 1);
        final batch = rows(data);
        result.addAll(batch.map(CompetitionMark.fromMap));
        if (batch.length < page) break;
      }
      return result;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// One child's mark in each competition, with the competition itself,
  /// newest week first. Someone who may not read them (RLS) gets an empty list.
  Future<List<(Competition, int)>> childMarks(String childId) async {
    try {
      final data = await Db.from(Db.tCompetitionMarks)
          .select('mark, competitions(*)')
          .eq('child_id', childId);
      final result = <(Competition, int)>[];
      for (final r in rows(data)) {
        final c = r['competitions'];
        if (c is! Map<String, dynamic>) continue;
        result.add((Competition.fromMap(c), (r['mark'] as num?)?.toInt() ?? 0));
      }
      result.sort((a, b) => b.$1.weekDate.compareTo(a.$1.weekDate));
      return result;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
