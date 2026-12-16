import '../../core/utils/arabic_sort.dart';
import '../models/competition_setup.dart';
import 'competition_board.dart';
import 'competition_dates.dart';
import 'competition_sheet.dart';

/// A mark to add: the stage and the paper counted from 0 in the year's setup.
typedef ImportMark = ({int stage, int paper, String childId, int mark});

/// What importing the grades sheet into a year will do, worked out from what
/// the person chose so far. Nothing is saved here.
///
/// A year without stages takes the sheet's stages, papers and levels. A year
/// already set up only takes the marks it is missing.
class SheetImport {
  SheetImport({
    required this.sheet,
    required this.matches,
    required this.setup,
    required this.board,
    required this.blocked,
    required this.today,
  });

  final CompetitionSheet sheet;
  final List<SheetMatch> matches;
  final CompetitionSetup setup;
  final CompetitionBoard board;

  /// Saturdays no paper can take, without the old tests' (they may go).
  final Set<DateTime> blocked;
  final DateTime today;

  /// The old tests to leave in the app.
  final keep = <String>{};

  DateTime? _first;

  bool get isNewYear => setup.stages.isEmpty;

  /// The same choices on the year as it is now on the server.
  SheetImport on(CompetitionSetup setup, CompetitionBoard board,
          Set<DateTime> blocked) =>
      SheetImport(
        sheet: sheet,
        matches: matches,
        setup: setup,
        board: board,
        blocked: blocked,
        today: today,
      )
        .._first = _first
        ..keep.addAll(keep);

  // ------------------------------------------------------------------- names

  String? childName(String? id) =>
      board.children.where((c) => c.id == id).firstOrNull?.name;

  /// How many names still need a choice.
  int get waiting =>
      matches.where((m) => !m.skipped && m.childId == null).length;

  bool get ready =>
      sheetReady(matches) &&
      inFuture == null &&
      (isNewYear || newMarks > 0);

  // ------------------------------------------------------------------- dates

  CompetitionDates get _dates => CompetitionDates({
        ...blocked,
        for (final p in setup.unstaged)
          if (keep.contains(p.id)) p.date!,
      });

  /// Until it is chosen, the one that puts the last graded paper on the last
  /// Saturday.
  DateTime get first => _first ?? _dates.firstFor(sheet.gradedPapers, today);
  set first(DateTime day) => _first = day;

  bool isFree(DateTime day) =>
      day.weekday == DateTime.saturday && !_dates.blocked.contains(day);

  /// Every paper of a new year on its Saturday.
  List<({SheetPaper paper, DateTime date, bool graded})> get dated {
    if (!isNewYear) return const [];
    final papers = [for (final s in sheet.stages) ...s.papers];
    final dates = _dates.layOut(
      [for (var i = 0; i < papers.length; i++) DatedPaper(key: '$i')],
      first: first,
    )!;
    return [
      for (final (i, p) in papers.indexed)
        (paper: p, date: dates['$i']!, graded: i < sheet.gradedPapers),
    ];
  }

  /// The first paper that has marks but a Saturday still to come.
  ({SheetPaper paper, DateTime date, bool graded})? get inFuture =>
      dated.where((d) => d.graded && d.date.isAfter(today)).firstOrNull;

  // ----------------------------------------------------------------- saving

  List<String> get deleteIds => [
        if (isNewYear)
          for (final p in setup.unstaged)
            if (!keep.contains(p.id)) p.id!,
      ];

  /// Null when the year is set up already.
  CompetitionSetup? get newSetup {
    if (!isNewYear) return null;
    final dates = dated.iterator;
    return setup.copyWith(levels: sheet.levels, stages: [
      for (final s in sheet.stages)
        SetupStage(name: s.name, papers: [
          for (final p in s.papers)
            SetupPaper(
              title: p.title,
              maxMark: p.maxMark,
              date: (dates..moveNext()).current.date,
            ),
        ]),
    ]);
  }

  /// Where a paper of the sheet is in the app: the stage in the same place,
  /// the paper of the same name. Null when the app doesn't have it.
  (int, int)? _inApp(int stage, int paper) {
    if (isNewYear) return (stage, paper);
    if (stage >= setup.stages.length) return null;
    final title = ArabicSort.key(sheet.stages[stage].papers[paper].title);
    final at = setup.stages[stage].papers
        .indexWhere((p) => ArabicSort.key(p.title) == title);
    return at < 0 ? null : (stage, at);
  }

  SetupPaper? _paperAt((int, int) at) =>
      isNewYear ? null : setup.stages[at.$1].papers[at.$2];

  /// The sheet's papers the app doesn't have: their marks are left out.
  List<SheetPaper> get missing => [
        for (final (i, s) in sheet.stages.indexed)
          for (final (j, p) in s.papers.indexed)
            if (_inApp(i, j) == null) p,
      ];

  Iterable<
      ({
        SheetRow row,
        String childId,
        String title,
        (int, int) at,
        int mark
      })> get _linked sync* {
    for (final m in matches) {
      final childId = m.childId;
      if (m.skipped || childId == null) continue;
      for (final MapEntry(key: (stage, paper), value: mark)
          in m.row.marks.entries) {
        final at = _inApp(stage, paper);
        if (at == null) continue;
        yield (
          row: m.row,
          childId: childId,
          title: sheet.stages[stage].papers[paper].title,
          at: at,
          mark: mark,
        );
      }
    }
  }

  bool _fits((int, int) at, int mark) =>
      mark <= (_paperAt(at)?.maxMark ?? mark);

  /// Marks over the full mark the paper has in the app: left out.
  List<SheetBadCell> get tooHigh => [
        for (final l in _linked)
          if (!_fits(l.at, l.mark))
            SheetBadCell(
              row: l.row.row,
              name: l.row.name,
              paper: l.title,
              text: '${l.mark}',
            ),
      ];

  List<ImportMark> get marks => [
        for (final l in _linked)
          if (_fits(l.at, l.mark))
            (
              stage: l.at.$1,
              paper: l.at.$2,
              childId: l.childId,
              mark: l.mark,
            ),
      ];

  /// How many of [marks] the app doesn't have yet.
  int get newMarks => marks.where((m) {
        final paper = _paperAt((m.stage, m.paper));
        return paper == null || board.markOf(m.childId, paper.id!) == null;
      }).length;

  /// Marks the app already has, with another number. The app's stay.
  List<({BoardChild child, String paper, int inSheet, int inApp})>
      get differences {
    final children = {for (final c in board.children) c.id: c};
    return [
      for (final l in _linked)
        if (_paperAt(l.at) case final paper?)
          if (board.markOf(l.childId, paper.id!) case final mark?
              when mark != l.mark)
            if (children[l.childId] case final child?)
              (child: child, paper: l.title, inSheet: l.mark, inApp: mark),
    ];
  }
}
