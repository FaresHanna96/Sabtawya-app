import '../../core/utils/arabic_sort.dart';
import '../../core/utils/ranking.dart';
import '../models/child.dart';
import '../models/competition.dart';

/// A child as the competitions see them. For a past year the class is the one
/// the marks were entered under.
class BoardChild {
  const BoardChild({
    required this.id,
    required this.name,
    required this.classId,
    required this.className,
    required this.gender,
  });

  final String id;
  final String name;
  final String classId;
  final String className;
  final Gender gender;
}

class BoardScore {
  const BoardScore({
    required this.total,
    required this.max,
    required this.papers,
    required this.level,
  });

  final int total;

  /// The full marks of every counted paper, handed in or not.
  final int max;

  /// How many papers the child handed in.
  final int papers;

  /// Null while no paper has marks.
  final CompetitionLevel? level;

  double get percent => max == 0 ? 0 : total * 100 / max;
}

class BoardRow {
  const BoardRow({
    required this.place,
    required this.child,
    required this.score,
  });

  final int place;
  final BoardChild child;
  final BoardScore score;
}

/// How many of one class are in each level.
class ClassLevels {
  const ClassLevels({
    required this.classId,
    required this.className,
    required this.children,
    required this.first,
    required this.second,
    required this.third,
    required this.none,
  });

  final String classId;
  final String className;
  final int children;
  final int first;
  final int second;
  final int third;
  final int none;
}

/// A year's competitions and the papers outside them, read once.
class YearCompetitions {
  YearCompetitions({
    required List<CompetitionGroup> groups,
    required List<CompetitionStage> stages,
    required List<Competition> papers,
    required List<CompetitionMark> marks,
    required List<BoardChild> children,
    Set<String> held = const {},
  })  : groups = [...groups]..sort((a, b) => a.position.compareTo(b.position)),
        _marks = marks,
        _held = held,
        _all = CompetitionBoard(
            stages: stages,
            papers: papers,
            marks: marks,
            children: children,
            held: held);

  final List<CompetitionGroup> groups;
  final List<CompetitionMark> _marks;
  final Set<String> _held;
  final CompetitionBoard _all;

  /// Old papers in no competition, and so in no total.
  List<Competition> get unstaged => [
        for (final p in _all._papers)
          if (p.stageId == null) p,
      ];

  /// See [CompetitionBoard.next], over all the competitions.
  Competition? get next => _all.next;

  List<BoardChild> get children => _all.children;

  bool hasMarks(String paperId) => _all.hasMarks(paperId);

  int handedIn(String paperId) => _all.handedIn(paperId);

  CompetitionStage? stageOf(Competition paper) =>
      _all.stages.where((s) => s.id == paper.stageId).firstOrNull;

  CompetitionGroup? group(String? id) =>
      groups.where((g) => g.id == id).firstOrNull;

  /// The competition [paper] is in; everything for an old one in none.
  CompetitionBoard boardWith(Competition paper) {
    final stage = stageOf(paper);
    return stage == null ? _all : boardOf(stage.groupId);
  }

  /// One competition alone: its stages, papers, marks and levels.
  CompetitionBoard boardOf(String groupId) {
    final stages = [
      for (final s in _all.stages)
        if (s.groupId == groupId) s,
    ];
    final stageIds = {for (final s in stages) s.id};
    final papers = [
      for (final p in _all._papers)
        if (stageIds.contains(p.stageId)) p,
    ];
    final paperIds = {for (final p in papers) p.id};
    return CompetitionBoard(
      stages: stages,
      papers: papers,
      marks: [
        for (final m in _marks)
          if (paperIds.contains(m.competitionId)) m,
      ],
      children: children,
      held: _held.intersection(paperIds),
      levels: group(groupId)?.levels ?? const CompetitionLevels(),
    );
  }
}

/// One competition: the totals, the levels and the places, the same
/// for every page, report and export.
///
/// A paper counts once it has a mark, so a level is always out of what has
/// been held so far. [held] are papers with marks the reader may not see.
/// [children] come in class order, then by name.
class CompetitionBoard {
  CompetitionBoard({
    required List<CompetitionStage> stages,
    required List<Competition> papers,
    required List<CompetitionMark> marks,
    required this.children,
    this.levels = const CompetitionLevels(),
    Set<String> held = const {},
  })  : stages = [...stages]..sort((a, b) => a.position.compareTo(b.position)),
        _papers = [...papers]..sort((a, b) => a.weekDate.compareTo(b.weekDate)),
        _counted = {...held, for (final m in marks) m.competitionId} {
    for (final m in marks) {
      (_marks[m.childId] ??= {})[m.competitionId] = m.mark;
    }
  }

  final List<CompetitionStage> stages;
  final List<BoardChild> children;
  final CompetitionLevels levels;
  final List<Competition> _papers;
  final Set<String> _counted;

  /// Child → paper → mark.
  final Map<String, Map<String, int>> _marks = {};

  /// The papers of a stage by date; every stage's when null.
  List<Competition> papersOf(String? stageId) => [
        for (final p in _papers)
          if (p.stageId != null && (stageId == null || p.stageId == stageId)) p,
      ];

  bool hasMarks(String paperId) => _counted.contains(paperId);

  List<Competition> countedIn(String? stageId) => [
        for (final p in papersOf(stageId))
          if (hasMarks(p.id)) p,
      ];

  /// The first paper after every one that has marks. An earlier one left
  /// without marks was missed, it isn't next.
  Competition? get next {
    final papers = papersOf(null);
    final last = papers.lastIndexWhere((p) => hasMarks(p.id));
    return last + 1 < papers.length ? papers[last + 1] : null;
  }

  int? markOf(String childId, String paperId) => _marks[childId]?[paperId];

  /// The latest paper by its day that the child handed in.
  Competition? lastHandedIn(String childId) => papersOf(null)
      .where((p) => markOf(childId, p.id) != null)
      .lastOrNull;

  int handedIn(String paperId, {Set<String> classIds = const {}}) =>
      childrenIn(classIds).where((c) => markOf(c.id, paperId) != null).length;

  /// The papers of every stage in [stageIds]; all of them when empty.
  List<Competition> papersIn(Set<String> stageIds) => [
        for (final p in papersOf(null))
          if (stageIds.isEmpty || stageIds.contains(p.stageId)) p,
      ];

  BoardScore scoreOf(String childId, {String? stageId}) =>
      _score(childId, countedIn(stageId));

  /// Out of [papers] alone.
  BoardScore scoreIn(String childId, List<Competition> papers) =>
      _score(childId, [
        for (final p in papers)
          if (hasMarks(p.id)) p,
      ]);

  BoardScore _score(String childId, List<Competition> counted) {
    var total = 0;
    var max = 0;
    var papers = 0;
    for (final p in counted) {
      max += p.maxMark;
      final mark = markOf(childId, p.id);
      if (mark == null) continue;
      total += mark;
      papers++;
    }
    return BoardScore(
      total: total,
      max: max,
      papers: papers,
      level: max == 0 ? null : levels.of(total, max),
    );
  }

  /// Who is in [classIds]; everyone when empty.
  Iterable<BoardChild> childrenIn(Set<String> classIds) => classIds.isEmpty
      ? children
      : children.where((c) => classIds.contains(c.classId));

  /// Who handed in at least one paper, best first. Equal totals share a place.
  List<BoardRow> ranking({
    String? stageId,
    Set<String> classIds = const {},
  }) {
    final counted = countedIn(stageId);
    final scored = [
      for (final c in childrenIn(classIds)) (child: c, score: _score(c.id, counted)),
    ]
      ..removeWhere((r) => r.score.papers == 0)
      ..sort((a, b) {
        final byTotal = b.score.total.compareTo(a.score.total);
        return byTotal != 0
            ? byTotal
            : ArabicSort.compare(a.child.name, b.child.name);
      });
    final places =
        sharedPlaces(scored, (a, b) => a.score.total == b.score.total);
    return [
      for (final (i, r) in scored.indexed)
        BoardRow(place: places[i], child: r.child, score: r.score),
    ];
  }

  /// Every class, in the children's order, with how many are in each level.
  List<ClassLevels> classLevels({String? stageId}) =>
      classLevelsIn(countedIn(stageId));

  /// Out of [counted] alone, all of them with marks.
  List<ClassLevels> classLevelsIn(List<Competition> counted) {
    final byClass = <String, List<BoardChild>>{};
    for (final c in children) {
      (byClass[c.classId] ??= []).add(c);
    }
    return [
      for (final group in byClass.values) _levelsOf(group, counted),
    ];
  }

  ClassLevels _levelsOf(List<BoardChild> group, List<Competition> counted) {
    final count = <CompetitionLevel, int>{};
    for (final c in group) {
      final level = _score(c.id, counted).level ?? CompetitionLevel.none;
      count[level] = (count[level] ?? 0) + 1;
    }
    return ClassLevels(
      classId: group.first.classId,
      className: group.first.className,
      children: group.length,
      first: count[CompetitionLevel.first] ?? 0,
      second: count[CompetitionLevel.second] ?? 0,
      third: count[CompetitionLevel.third] ?? 0,
      none: count[CompetitionLevel.none] ?? 0,
    );
  }

  /// Who has no mark in this paper.
  List<BoardChild> missing(
    String paperId, {
    Set<String> classIds = const {},
  }) =>
      [
        for (final c in childrenIn(classIds))
          if (markOf(c.id, paperId) == null) c,
      ];
}
