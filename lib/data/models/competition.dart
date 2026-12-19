import '../../core/l10n/app_strings.dart';
import 'child.dart' show BirthdayGift;
import 'parsers.dart';

/// A stage's gift marked received: who marked it, and when. The same as a
/// birthday gift's mark.
typedef StageGift = BirthdayGift;

class Competition {
  const Competition({
    required this.id,
    required this.title,
    required this.weekDate,
    required this.maxMark,
    required this.createdBy,
    required this.createdAt,
    this.yearId,
    this.stageId,
  });

  final String id;
  final String title;
  final DateTime weekDate;
  final int maxMark;
  final String createdBy;
  final DateTime createdAt;
  final String? yearId;

  /// Null for an old paper outside the competitions: it is in no total.
  final String? stageId;

  factory Competition.fromMap(Map<String, dynamic> map) => Competition(
        id: asText(map['id']),
        title: asText(map['title']),
        weekDate: asDate(map['week_date']),
        maxMark: asInt(map['max_mark'], 10),
        createdBy: asText(map['created_by']),
        createdAt: asDate(map['created_at']),
        yearId: asTextOrNull(map['year_id']),
        stageId: asTextOrNull(map['stage_id']),
      );

  Competition copyWith({
    String? title,
    DateTime? weekDate,
    int? maxMark,
    String? yearId,
  }) =>
      Competition(
        id: id,
        title: title ?? this.title,
        weekDate: weekDate ?? this.weekDate,
        maxMark: maxMark ?? this.maxMark,
        createdBy: createdBy,
        createdAt: createdAt,
        yearId: yearId ?? this.yearId,
        stageId: stageId,
      );
}

class CompetitionMark {
  const CompetitionMark({
    required this.id,
    required this.competitionId,
    required this.childId,
    required this.mark,
    required this.markedBy,
    required this.markedAt,
    this.className,
  });

  final String id;
  final String competitionId;
  final String childId;
  final int mark;
  final String markedBy;
  final DateTime markedAt;

  /// The child's class when the mark was entered.
  final String? className;

  factory CompetitionMark.fromMap(Map<String, dynamic> map) => CompetitionMark(
        id: asText(map['id']),
        competitionId: asText(map['competition_id']),
        childId: asText(map['child_id']),
        mark: asInt(map['mark']),
        markedBy: asText(map['marked_by']),
        markedAt: asDate(map['marked_at']).toLocal(),
        className: asTextOrNull(map['class_name']),
      );
}

/// One competition of the year (مسابقة): stages of weekly papers, with its
/// own levels.
class CompetitionGroup {
  const CompetitionGroup({
    required this.id,
    required this.name,
    required this.position,
    required this.levels,
  });

  final String id;
  final String name;
  final int position;
  final CompetitionLevels levels;

  factory CompetitionGroup.fromMap(Map<String, dynamic> map) =>
      CompetitionGroup(
        id: asText(map['id']),
        name: asText(map['name']),
        position: asInt(map['position']),
        levels: CompetitionLevels.fromMap(map),
      );
}

/// One stage (مرحلة) of a competition: its papers follow each other by date.
class CompetitionStage {
  const CompetitionStage({
    required this.id,
    required this.yearId,
    required this.groupId,
    required this.name,
    required this.position,
    this.closedAt,
  });

  final String id;
  final String yearId;
  final String groupId;
  final String name;
  final int position;

  /// When «قفل المرحلة» was pressed; null while it is open. Only a closed
  /// stage's gifts are marked.
  final DateTime? closedAt;

  bool get isClosed => closedAt != null;

  factory CompetitionStage.fromMap(Map<String, dynamic> map) =>
      CompetitionStage(
        id: asText(map['id']),
        yearId: asText(map['year_id']),
        groupId: asText(map['group_id']),
        name: asText(map['name']),
        position: asInt(map['position']),
        closedAt: map['closed_at'] == null
            ? null
            : asDate(map['closed_at']).toLocal(),
      );
}

/// How a child did out of the papers so far.
enum CompetitionLevel {
  first(AppStrings.competitionLevelFirst),
  second(AppStrings.competitionLevelSecond),
  third(AppStrings.competitionLevelThird),
  none(AppStrings.competitionLevelNone);

  const CompetitionLevel(this.label);

  final String label;
}

/// The percentage each level starts from.
class CompetitionLevels {
  const CompetitionLevels({
    this.firstPct = 85,
    this.secondPct = 50,
    this.thirdPct = 1,
  });

  final int firstPct;
  final int secondPct;
  final int thirdPct;

  factory CompetitionLevels.fromMap(Map<String, dynamic> map) =>
      CompetitionLevels(
        firstPct: asInt(map['first_pct'], 85),
        secondPct: asInt(map['second_pct'], 50),
        thirdPct: asInt(map['third_pct'], 1),
      );

  /// In whole numbers, so exactly 85% is never lost to rounding.
  CompetitionLevel of(int total, int max) {
    bool from(int pct) => total * 100 >= pct * max;
    if (from(firstPct)) return CompetitionLevel.first;
    if (from(secondPct)) return CompetitionLevel.second;
    if (from(thirdPct)) return CompetitionLevel.third;
    return CompetitionLevel.none;
  }
}
