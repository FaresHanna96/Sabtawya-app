import '../models/competition.dart';
import '../models/competition_setup.dart';
import 'competition_dates.dart';

/// What a change does: the new setup, the papers it adds or edits with their
/// Saturdays, and the other papers whose Saturday changes with it.
class PlannedChange {
  const PlannedChange({
    required this.setup,
    required this.added,
    required this.moved,
  });

  final CompetitionSetup setup;
  final List<SetupPaper> added;
  final List<({SetupPaper paper, DateTime from, DateTime to})> moved;

  /// The last Saturday of everything it adds or moves.
  DateTime get lastDay => [
        for (final p in added) p.date!,
        for (final m in moved) m.to,
      ].reduce((a, b) => a.isAfter(b) ? a : b);
}

/// Every change of a year's competitions, stages and papers, with the dates it
/// leads to. Null means it can't be done: a paper with marks never moves, and
/// the ones before it have no free Saturday left.
class CompetitionPlanner {
  CompetitionPlanner(this.setup, this.blocked, {DateTime? today})
      : today = today ?? DateTime.now();

  final CompetitionSetup setup;

  /// Saturdays no paper can take (see [CompetitionDates.blocked]).
  final Set<DateTime> blocked;
  final DateTime today;

  CompetitionDates get _dates => CompetitionDates(blocked);

  bool _isFree(DateTime day) =>
      day.weekday == DateTime.saturday && !blocked.contains(day);

  /// The first free Saturday after [last], never one already gone.
  DateTime _after(DateTime? last) {
    final next =
        last == null ? today : DateTime(last.year, last.month, last.day + 7);
    return _dates.nextFree(next.isAfter(today) ? next : today);
  }

  /// The last paper's day up to the end of [groupId]; of the year when null.
  DateTime? _lastOf(String? groupId) {
    DateTime? last;
    for (final g in setup.groups) {
      last = g.papers.lastOrNull?.date ?? last;
      if (g.id == groupId) break;
    }
    return last;
  }

  // -------------------------------------------------- competitions and stages

  /// The Saturday offered for new papers at the end of [groupId], or for a new
  /// competition when null.
  DateTime startOf(String? groupId) => _after(_lastOf(groupId));

  bool canStart(DateTime day, String? groupId) {
    if (!_isFree(day)) return false;
    if (groupId != null) {
      final last = _lastOf(groupId);
      return last == null || day.isAfter(last);
    }
    // Not in the middle of another one. One without marks can wait for it.
    return setup.groups.every((g) =>
        g.papers.isEmpty ||
        day.isAfter(g.papers.last.date!) ||
        day.isBefore(g.papers.first.date!) ||
        (day == g.papers.first.date && !g.papers.first.hasMarks));
  }

  /// A new competition from [first], its papers one each Saturday. Those that
  /// come after it wait for it. Null too when [first] is inside another one.
  PlannedChange? addGroup({
    required String name,
    required List<SetupStage> stages,
    required DateTime first,
    CompetitionLevels levels = const CompetitionLevels(),
  }) {
    final at = setup.groups.indexWhere(
        (g) => g.papers.isNotEmpty && !g.papers.first.date!.isBefore(first));
    final group = SetupGroup(
      name: name.trim(),
      levels: levels,
      stages: _from(first, stages),
    );
    final planned = _planned([...setup.groups]
      ..insert(at < 0 ? setup.groups.length : at, group));
    final start = planned?.added.firstOrNull?.date;
    return start == group.papers.firstOrNull?.date ? planned : null;
  }

  /// A new stage at the end of [groupId], its papers one each Saturday.
  PlannedChange? addStage({
    required String groupId,
    required SetupStage stage,
    required DateTime first,
  }) =>
      _planned([
        for (final g in setup.groups)
          g.id == groupId
              ? g.copyWith(stages: [
                  ...g.stages,
                  ..._from(first, [stage]),
                ])
              : g,
      ]);

  /// [stages] with their papers one each free Saturday from [first].
  List<SetupStage> _from(DateTime first, List<SetupStage> stages) {
    DateTime? last;
    DateTime next() {
      final l = last;
      return last = _dates.nextFree(
          l == null ? first : DateTime(l.year, l.month, l.day + 7));
    }

    return [
      for (final s in stages)
        s.copyWith(name: s.name.trim(), papers: [
          for (final p in s.papers)
            p.copyWith(title: p.title.trim(), date: next()),
        ]),
    ];
  }

  CompetitionSetup changeGroup(String groupId,
          {String? name, CompetitionLevels? levels}) =>
      setup.copyWith(groups: [
        for (final g in setup.groups)
          g.id == groupId ? g.copyWith(name: name?.trim(), levels: levels) : g,
      ]);

  /// Every stage through [change], which leaves one out by returning null.
  CompetitionSetup _stages(SetupStage? Function(SetupStage stage) change) =>
      setup.copyWith(groups: [
        for (final g in setup.groups)
          g.copyWith(stages: [
            for (final s in g.stages)
              if (change(s) case final changed?) changed,
          ]),
      ]);

  CompetitionSetup renameStage(String stageId, String name) =>
      _stages((s) => s.id == stageId ? s.copyWith(name: name.trim()) : s);

  CompetitionSetup? removeStage(String stageId) =>
      setup.stages.any((s) => s.id == stageId && s.hasMarks)
          ? null
          : _stages((s) => s.id == stageId ? null : s);

  // ------------------------------------------------------------------- papers

  SetupPaper? paper(String? id) =>
      setup.papers.where((p) => p.id == id).firstOrNull;

  /// The day of the paper before [paperId], or before a new one at the end of
  /// [stageId].
  DateTime? _before(String stageId, String? paperId) {
    DateTime? last;
    for (final s in setup.stages) {
      for (final p in s.papers) {
        if (p.id == paperId) return last;
        last = p.date;
      }
      if (paperId == null && s.id == stageId) break;
    }
    return last;
  }

  /// The day a paper has, or the one offered for a new one.
  DateTime dayFor({required String stageId, String? paperId}) =>
      paper(paperId)?.date ?? _after(_before(stageId, null));

  bool canHold(DateTime day, {required String stageId, String? paperId}) {
    if (day == paper(paperId)?.date) return true;
    final before = _before(stageId, paperId);
    return _isFree(day) && (before == null || day.isAfter(before));
  }

  /// Adds a paper at the end of [stageId], or changes [paperId], on [day].
  /// Later papers move only when it lands on them.
  PlannedChange? putPaper({
    String? paperId,
    required String stageId,
    required String title,
    required int maxMark,
    required DateTime day,
  }) {
    final put = SetupPaper(
      id: paperId,
      title: title.trim(),
      maxMark: maxMark,
      date: day,
      marks: paper(paperId)?.marks ?? 0,
    );
    return _planned(
      _stages((s) => s.copyWith(papers: [
            for (final p in s.papers) p.id == paperId ? put : p,
            if (paperId == null && s.id == stageId) put,
          ])).groups,
      edited: paperId,
    );
  }

  CompetitionSetup? removePaper(String paperId) =>
      paper(paperId)?.hasMarks ?? false
          ? null
          : _stages((s) => s.copyWith(papers: [
                for (final p in s.papers)
                  if (p.id != paperId) p,
              ]));

  /// The new days when [paperId] and every later paper move a week.
  Map<String, DateTime>? shift(String paperId, {required bool later}) {
    final papers = [for (final p in setup.papers) _dated(p.id!, p)];
    return later
        ? _dates.postpone(papers, paperId)
        : _dates.advance(papers, paperId);
  }

  // -------------------------------------------------------------------- dates

  static DatedPaper _dated(String key, SetupPaper p) =>
      DatedPaper(key: key, date: p.date!, hasMarks: p.hasMarks);

  /// [groups] with every paper on its Saturday. [edited] isn't in `moved`.
  PlannedChange? _planned(List<SetupGroup> groups, {String? edited}) {
    final all = [for (final g in groups) ...g.papers];
    final dates = _dates.layOut([
      for (final (i, p) in all.indexed) _dated('$i', p),
    ]);
    if (dates == null) return null;
    var i = 0;
    final result = [
      for (final g in groups)
        g.copyWith(stages: [
          for (final s in g.stages)
            s.copyWith(papers: [
              for (final p in s.papers) p.copyWith(date: dates['${i++}']),
            ]),
        ]),
    ];
    final old = {for (final p in setup.papers) p.id: p.date!};
    final papers = [for (final g in result) ...g.papers];
    return PlannedChange(
      setup: setup.copyWith(groups: result),
      added: [
        for (final p in papers)
          if (p.id == edited) p,
      ],
      moved: [
        for (final p in papers)
          if (p.id != null && p.id != edited && old[p.id] != p.date)
            (paper: p, from: old[p.id]!, to: p.date!),
      ],
    );
  }
}
