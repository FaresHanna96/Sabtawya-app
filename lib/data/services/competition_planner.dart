import '../models/competition_setup.dart';
import 'competition_dates.dart';

/// What saving a paper does: the new setup, the paper's Saturday, and the
/// other papers whose Saturday changes with it.
class PlannedPaper {
  const PlannedPaper({
    required this.setup,
    required this.date,
    required this.moved,
  });

  final CompetitionSetup setup;
  final DateTime date;
  final List<({SetupPaper paper, DateTime from, DateTime to})> moved;
}

/// Every change of a year's papers and stages, with the dates it leads to.
/// Null means it can't be done: a paper with marks never moves, and the ones
/// before it have no free Saturday left.
class CompetitionPlanner {
  CompetitionPlanner(this.setup, this.blocked, {DateTime? today})
      : today = today ?? DateTime.now();

  final CompetitionSetup setup;

  /// Saturdays no paper can take (see [CompetitionDates.blocked]).
  final Set<DateTime> blocked;
  final DateTime today;

  /// Whether [paperId] is the year's first paper.
  bool isFirst(String paperId) => setup.papers.firstOrNull?.id == paperId;

  bool get hasMarks => setup.papers.any((p) => p.hasMarks);

  /// Whether the form asks for the Saturday: only for the year's first paper
  /// (or with none yet), while nothing has marks. The others follow it.
  bool asksFirstSaturday(String? paperId) =>
      setup.papers.isEmpty || (paperId != null && isFirst(paperId) && !hasMarks);

  bool isFree(DateTime saturday) =>
      saturday.weekday == DateTime.saturday && !blocked.contains(saturday);

  DateTime nextFree(DateTime from) => CompetitionDates(blocked).nextFree(from);

  /// Adds a paper, or changes [paperId], in the stage [stageId] or in a new
  /// one called [newStage] after the others.
  ///
  /// [first]: the year's first Saturday, when the form asks for it. [inTurn]:
  /// straight after the paper before it, even on a Saturday already gone.
  PlannedPaper? put({
    String? paperId,
    required String title,
    required int maxMark,
    String? stageId,
    String? newStage,
    DateTime? first,
    bool inTurn = false,
  }) {
    final outside = setup.unstaged.where((p) => p.id == paperId).firstOrNull;
    final before =
        outside ?? setup.papers.where((p) => p.id == paperId).firstOrNull;
    final paper = SetupPaper(
      id: paperId,
      title: title.trim(),
      maxMark: maxMark,
      // From outside the stages it keeps its day only when it has marks.
      date: outside != null && !outside.hasMarks ? null : before?.date,
      marks: before?.marks ?? 0,
    );

    final target = newStage == null
        ? setup.stages.indexWhere((s) => s.id == stageId)
        : setup.stages.length;
    final stages = [
      for (final (i, s) in setup.stages.indexed)
        s.copyWith(papers: [
          for (final p in s.papers)
            if (before == null || p.id != paperId)
              p
            else if (i == target)
              paper,
        ]),
      if (newStage != null) SetupStage(name: newStage.trim(), papers: const []),
    ];
    if (!stages[target].papers.contains(paper)) {
      final papers = [...stages[target].papers];
      final at = paper.hasMarks
          ? papers.indexWhere((p) => p.date!.isAfter(paper.date!))
          : -1;
      papers.insert(at < 0 ? papers.length : at, paper);
      stages[target] = stages[target].copyWith(papers: papers);
    }

    final firstNow = setup.papers.firstOrNull?.date;
    final result = _dated(
      stages,
      // Its own old day is free for it.
      blocked: outside == null ? blocked : blocked.difference({outside.date}),
      first: first ?? firstNow ?? paper.date ?? nextFree(today),
      restart: first != null && firstNow != null && first != firstNow,
      notBefore: inTurn || first != null ? null : today,
    );
    if (result == null) return null;

    final old = {for (final p in setup.papers) p.id: p.date!};
    final all = [for (final s in result) ...s.papers];
    return PlannedPaper(
      setup: setup.copyWith(
        stages: result,
        unstaged: [
          for (final p in setup.unstaged)
            if (p.id != paperId) p,
        ],
      ),
      date: all.firstWhere((p) => p.id == paperId).date!,
      moved: [
        for (final p in all)
          if (p.id != null && p.id != paperId && old[p.id] != p.date)
            (paper: p, from: old[p.id]!, to: p.date!),
      ],
    );
  }

  /// [by] is -1 for earlier, 1 for later, inside its own stage.
  CompetitionSetup? movePaper(String paperId, int by) {
    final s = setup.stages
        .indexWhere((s) => s.papers.any((p) => p.id == paperId));
    final papers = [...setup.stages[s].papers];
    final from = papers.indexWhere((p) => p.id == paperId);
    final to = from + by;
    if (to < 0 || to >= papers.length) return null;
    if (papers[from].hasMarks || papers[to].hasMarks) return null;
    papers.insert(to, papers.removeAt(from));
    return _arranged([...setup.stages]..[s] =
        setup.stages[s].copyWith(papers: papers));
  }

  CompetitionSetup? moveStage(String stageId, int by) {
    final stages = [...setup.stages];
    final from = stages.indexWhere((s) => s.id == stageId);
    final to = from + by;
    if (to < 0 || to >= stages.length) return null;
    if (stages[from].hasMarks || stages[to].hasMarks) return null;
    stages.insert(to, stages.removeAt(from));
    return _arranged(stages);
  }

  CompetitionSetup? removePaper(String paperId) {
    if (setup.papers.any((p) => p.id == paperId && p.hasMarks)) return null;
    return setup.copyWith(stages: [
      for (final s in setup.stages)
        s.copyWith(papers: [
          for (final p in s.papers)
            if (p.id != paperId) p,
        ]),
    ]);
  }

  CompetitionSetup? removeStage(String stageId) {
    if (setup.stages.any((s) => s.id == stageId && s.hasMarks)) return null;
    return setup.copyWith(stages: [
      for (final s in setup.stages)
        if (s.id != stageId) s,
    ]);
  }

  CompetitionSetup renameStage(String stageId, String name) =>
      setup.copyWith(stages: [
        for (final s in setup.stages)
          s.id == stageId ? s.copyWith(name: name.trim()) : s,
      ]);

  CompetitionSetup? _arranged(List<SetupStage> stages) {
    final first = setup.papers.firstOrNull?.date ?? today;
    final dated = _dated(stages, blocked: blocked, first: first);
    return dated == null ? null : setup.copyWith(stages: dated);
  }

  /// [stages] with every paper on its Saturday.
  static List<SetupStage>? _dated(
    List<SetupStage> stages, {
    required Set<DateTime> blocked,
    required DateTime first,
    bool restart = false,
    DateTime? notBefore,
  }) {
    String key(int stage, int paper) => '$stage/$paper';
    final dates = CompetitionDates(blocked).layOut(
      [
        for (final (i, s) in stages.indexed)
          for (final (j, p) in s.papers.indexed)
            DatedPaper(key: key(i, j), date: p.date, hasMarks: p.hasMarks),
      ],
      first: first,
      restart: restart,
      notBefore: notBefore,
    );
    if (dates == null) return null;
    return [
      for (final (i, s) in stages.indexed)
        s.copyWith(papers: [
          for (final (j, p) in s.papers.indexed) p.on(dates[key(i, j)]),
        ]),
    ];
  }
}
