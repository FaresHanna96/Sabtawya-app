import '../../core/l10n/app_strings.dart';
import '../models/competition_setup.dart';
import 'competition_board.dart';
import 'competition_dates.dart';
import 'competition_planner.dart';
import 'competition_sheet.dart';

/// A mark to add: the stage and the paper counted from 0 in the new
/// competition.
typedef ImportMark = ({int stage, int paper, String childId, int mark});

/// What importing the grades sheet will do, worked out from what the person
/// chose so far: a new competition with the sheet's stages, papers, levels and
/// marks. Nothing is saved here.
class SheetImport {
  SheetImport({
    required this.sheet,
    required this.matches,
    required this.setup,
    required this.children,
    required this.blocked,
    required this.today,
  });

  final CompetitionSheet sheet;
  final List<SheetMatch> matches;
  final CompetitionSetup setup;
  final List<BoardChild> children;

  /// Saturdays no paper can take, without the old tests' (they may go).
  final Set<DateTime> blocked;
  final DateTime today;

  /// What the new competition is called.
  String name = AppStrings.competitionImportName;

  /// The old tests to leave in the app.
  final keep = <String>{};

  DateTime? _first;

  /// The same choices on the year as it is now on the server.
  SheetImport on(CompetitionSetup setup, List<BoardChild> children,
          Set<DateTime> blocked) =>
      SheetImport(
        sheet: sheet,
        matches: matches,
        setup: setup,
        children: children,
        blocked: blocked,
        today: today,
      )
        ..name = name
        .._first = _first
        ..keep.addAll(keep);

  // ------------------------------------------------------------------- names

  String? childName(String? id) =>
      children.where((c) => c.id == id).firstOrNull?.name;

  /// How many names still need a choice.
  int get waiting =>
      matches.where((m) => !m.skipped && m.childId == null).length;

  bool get ready =>
      sheetReady(matches) &&
      name.trim().isNotEmpty &&
      newSetup != null &&
      inFuture == null;

  // ------------------------------------------------------------------- dates

  Set<DateTime> get _taken => {
        ...blocked,
        for (final p in setup.unstaged)
          if (keep.contains(p.id)) p.date!,
      };

  /// Until it is chosen, the one that puts the last graded paper on the last
  /// Saturday.
  DateTime get first =>
      _first ?? CompetitionDates(_taken).firstFor(sheet.gradedPapers, today);
  set first(DateTime day) => _first = day;

  bool isFree(DateTime day) =>
      day.weekday == DateTime.saturday && !_taken.contains(day);

  PlannedChange? get _planned =>
      CompetitionPlanner(setup, _taken, today: today).addGroup(
        name: name,
        levels: sheet.levels,
        first: first,
        stages: [
          for (final s in sheet.stages)
            SetupStage(name: s.name, papers: [
              for (final p in s.papers)
                SetupPaper(title: p.title, maxMark: p.maxMark),
            ]),
        ],
      );

  /// Every paper of the sheet on its Saturday. Empty when there is no room.
  List<({SetupPaper paper, DateTime date, bool graded})> get dated => [
        for (final (i, p) in (_planned?.added ?? const []).indexed)
          (paper: p, date: p.date!, graded: i < sheet.gradedPapers),
      ];

  /// The first paper that has marks but a Saturday still to come.
  ({SetupPaper paper, DateTime date, bool graded})? get inFuture =>
      dated.where((d) => d.graded && d.date.isAfter(today)).firstOrNull;

  // ----------------------------------------------------------------- saving

  List<String> get deleteIds => [
        for (final p in setup.unstaged)
          if (!keep.contains(p.id)) p.id!,
      ];

  /// The year with the new competition. Null when papers that have marks are
  /// already on its Saturdays.
  CompetitionSetup? get newSetup => _planned?.setup;

  List<ImportMark> get marks => [
        for (final m in matches)
          if (!m.skipped && m.childId != null)
            for (final MapEntry(key: (stage, paper), value: mark)
                in m.row.marks.entries)
              (stage: stage, paper: paper, childId: m.childId!, mark: mark),
      ];
}
