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

  SetupPaper copyWith({String? title, DateTime? date}) => SetupPaper(
        id: id,
        title: title ?? this.title,
        maxMark: maxMark,
        date: date ?? this.date,
        marks: marks,
      );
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

/// One competition of the year: its levels, and its stages in order.
class SetupGroup {
  const SetupGroup({
    this.id,
    required this.name,
    this.levels = const CompetitionLevels(),
    required this.stages,
  });

  final String? id;
  final String name;
  final CompetitionLevels levels;
  final List<SetupStage> stages;

  Iterable<SetupPaper> get papers => stages.expand((s) => s.papers);

  /// Every mark in its papers.
  int get marks => papers.fold(0, (sum, p) => sum + p.marks);

  factory SetupGroup.fromMap(Map<String, dynamic> map) {
    final levels = map['levels'] as Map<String, dynamic>? ?? const {};
    return SetupGroup(
      id: asText(map['id']),
      name: asText(map['name']),
      levels: CompetitionLevels(
        firstPct: asInt(levels['first'], 85),
        secondPct: asInt(levels['second'], 50),
        thirdPct: asInt(levels['third'], 1),
      ),
      stages: [
        for (final s in map['stages'] as List? ?? const [])
          SetupStage.fromMap(s as Map<String, dynamic>),
      ],
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'levels': {
          'first': levels.firstPct,
          'second': levels.secondPct,
          'third': levels.thirdPct,
        },
        'stages': [for (final s in stages) s.toMap()],
      };

  SetupGroup copyWith({
    String? name,
    CompetitionLevels? levels,
    List<SetupStage>? stages,
  }) =>
      SetupGroup(
        id: id,
        name: name ?? this.name,
        levels: levels ?? this.levels,
        stages: stages ?? this.stages,
      );
}

/// A year's competitions in order, read and saved as one. [version] is
/// what the server compares to refuse a save over someone else's.
class CompetitionSetup {
  const CompetitionSetup({
    required this.version,
    required this.groups,
    this.unstaged = const [],
  });

  final String version;
  final List<SetupGroup> groups;

  /// Old papers outside the competitions. Saving leaves them alone.
  final List<SetupPaper> unstaged;

  Iterable<SetupStage> get stages => groups.expand((g) => g.stages);
  Iterable<SetupPaper> get papers => stages.expand((s) => s.papers);

  factory CompetitionSetup.fromMap(Map<String, dynamic> map) =>
      CompetitionSetup(
        version: asText(map['version']),
        groups: [
          for (final g in map['groups'] as List? ?? const [])
            SetupGroup.fromMap(g as Map<String, dynamic>),
        ],
        unstaged: [
          for (final p in map['unstaged'] as List? ?? const [])
            SetupPaper.fromMap(p as Map<String, dynamic>),
        ],
      );

  Map<String, dynamic> toMap() => {
        'groups': [for (final g in groups) g.toMap()],
      };

  CompetitionSetup copyWith({required List<SetupGroup> groups}) =>
      CompetitionSetup(version: version, groups: groups, unstaged: unstaged);
}
