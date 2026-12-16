import '../../core/utils/app_date_utils.dart';
import 'competition.dart';
import 'parsers.dart';

/// A paper as the year's setup lists it. Without an [id] it is new.
class SetupPaper {
  const SetupPaper({
    this.id,
    required this.title,
    this.maxMark = 10,
    this.date,
    this.marks = 0,
  });

  final String? id;
  final String title;
  final int maxMark;

  /// Null until the date rules give it one.
  final DateTime? date;

  /// How many children have a mark in it.
  final int marks;

  bool get hasMarks => marks > 0;

  factory SetupPaper.fromMap(Map<String, dynamic> map) => SetupPaper(
        id: asText(map['id']),
        title: asText(map['title']),
        maxMark: asInt(map['maxMark'], 10),
        date: AppDateUtils.dateOnly(asDate(map['weekDate'])),
        marks: asInt(map['marks']),
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'maxMark': maxMark,
        'weekDate': AppDateUtils.toIsoDate(date!),
      };

  SetupPaper on(DateTime? date) => SetupPaper(
      id: id, title: title, maxMark: maxMark, date: date, marks: marks);
}

class SetupStage {
  const SetupStage({this.id, required this.name, required this.papers});

  final String? id;
  final String name;
  final List<SetupPaper> papers;

  bool get hasMarks => papers.any((p) => p.hasMarks);

  factory SetupStage.fromMap(Map<String, dynamic> map) => SetupStage(
        id: asText(map['id']),
        name: asText(map['name']),
        papers: [
          for (final p in map['papers'] as List? ?? const [])
            SetupPaper.fromMap(p as Map<String, dynamic>),
        ],
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'papers': [for (final p in papers) p.toMap()],
      };

  SetupStage copyWith({String? name, List<SetupPaper>? papers}) => SetupStage(
      id: id, name: name ?? this.name, papers: papers ?? this.papers);
}

/// A year's levels, stages and papers, read and saved as one. [version] is
/// what the server compares to refuse a save over someone else's.
class CompetitionSetup {
  const CompetitionSetup({
    required this.version,
    required this.levels,
    required this.stages,
    this.unstaged = const [],
  });

  final String version;
  final CompetitionLevels levels;
  final List<SetupStage> stages;

  /// Papers outside the stages. Saving leaves them alone unless a stage
  /// lists them.
  final List<SetupPaper> unstaged;

  /// Whether [other] has the same stages and papers, in the same places and
  /// dates, with marks in the same ones.
  bool sameAs(CompetitionSetup other) => _shape == other._shape;

  String get _shape => [
        for (final s in stages)
          [
            s.id,
            s.name,
            for (final p in s.papers) [p.id, p.title, p.date, p.hasMarks],
          ],
      ].toString();

  Iterable<SetupPaper> get papers => stages.expand((s) => s.papers);

  factory CompetitionSetup.fromMap(Map<String, dynamic> map) {
    final levels = map['levels'] as Map<String, dynamic>? ?? const {};
    return CompetitionSetup(
      version: asText(map['version']),
      levels: CompetitionLevels(
        firstPct: asInt(levels['first'], 85),
        secondPct: asInt(levels['second'], 50),
        thirdPct: asInt(levels['third'], 1),
      ),
      stages: [
        for (final s in map['stages'] as List? ?? const [])
          SetupStage.fromMap(s as Map<String, dynamic>),
      ],
      unstaged: [
        for (final p in map['unstaged'] as List? ?? const [])
          SetupPaper.fromMap(p as Map<String, dynamic>),
      ],
    );
  }

  Map<String, dynamic> toMap() => {
        'levels': {
          'first': levels.firstPct,
          'second': levels.secondPct,
          'third': levels.thirdPct,
        },
        'stages': [for (final s in stages) s.toMap()],
      };

  CompetitionSetup copyWith({
    CompetitionLevels? levels,
    List<SetupStage>? stages,
    List<SetupPaper>? unstaged,
  }) =>
      CompetitionSetup(
        version: version,
        levels: levels ?? this.levels,
        stages: stages ?? this.stages,
        unstaged: unstaged ?? this.unstaged,
      );
}
