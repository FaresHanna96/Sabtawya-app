import 'child.dart';
import 'parsers.dart';
import 'profile.dart';

/// Lesson prep submission by a servant for a specific attendance session.
class LessonPrep {
  const LessonPrep({
    required this.id,
    required this.servantId,
    required this.servantName,
    required this.sessionId,
    required this.sessionDate,
    required this.status,
    required this.photos,
    this.adminComment,
    this.reviewedBy,
    this.reviewedAt,
    this.createdAt,
    this.sharedAt,
    this.className,
    this.servantGender,
    this.servantRole = AppRole.servant,
  });

  final String id;
  final String servantId;
  final String servantName;
  final String sessionId;
  final DateTime sessionDate;

  /// 'pending' | 'accepted' | 'commented'
  final String status;
  final List<LessonPrepPhoto> photos;
  final String? adminComment;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  /// When أمين الخدمة shared it as an example; null when not shared.
  final DateTime? sharedAt;

  /// The class of the Saturday it was prepared for (its grade picks the
  /// lesson it is shared under).
  final String? className;

  /// The servant's account gender and role, for «خدام الولاد» / «خدام البنات»
  /// in «التحضيرات»; null when the account never said.
  final Gender? servantGender;
  final AppRole servantRole;

  bool get isShared => sharedAt != null;

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isCommented => status == 'commented';

  factory LessonPrep.fromMap(Map<String, dynamic> map) {
    final rawPhotos = map['servant_lesson_prep_photos'];
    final photos = rawPhotos is List
        ? rawPhotos
            .map((p) => LessonPrepPhoto.fromMap(p as Map<String, dynamic>))
            .toList()
        : <LessonPrepPhoto>[];

    final session = map['attendance_sessions'] as Map<String, dynamic>?;
    final profile = map['profiles'] as Map<String, dynamic>?;

    return LessonPrep(
      id: asText(map['id']),
      servantId: asText(map['servant_id']),
      servantName: asText(profile?['full_name']),
      sessionId: asText(map['session_id']),
      sessionDate: asDate(session?['session_date']),
      status: asText(map['status'], 'pending'),
      photos: photos,
      adminComment: asTextOrNull(map['admin_comment']),
      reviewedBy: asTextOrNull(map['reviewed_by']),
      reviewedAt: asDateOrNull(map['reviewed_at'])?.toLocal(),
      createdAt: asDateOrNull(map['created_at']),
      sharedAt: asDateOrNull(map['shared_at']),
      className: asTextOrNull(
        (session?['classes'] as Map<String, dynamic>?)?['name'],
      ),
      servantGender: Gender.tryParse(asTextOrNull(profile?['gender'])),
      servantRole: AppRole.fromWire(profile?['role']),
    );
  }
}

/// One step in a prep's timeline.
class PrepEvent {
  const PrepEvent({
    required this.id,
    required this.kind,
    this.body,
    this.authorName = '',
    this.createdAt,
  });

  final String id;

  /// 'comment' (sent back with a comment) | 'accepted' | 'resent'
  final String kind;

  /// The comment written with it; null when there was none.
  final String? body;
  final String authorName;
  final DateTime? createdAt;

  factory PrepEvent.fromMap(Map<String, dynamic> map) => PrepEvent(
        id: asText(map['id']),
        kind: asText(map['kind'], 'comment'),
        body: asTextOrNull(map['body']),
        authorName: asText(map['author_name']),
        createdAt: asDateOrNull(map['created_at'])?.toLocal(),
      );
}

class LessonPrepPhoto {
  const LessonPrepPhoto({
    required this.id,
    required this.prepId,
    required this.storagePath,
    this.createdAt,
  });

  final String id;
  final String prepId;
  final String storagePath;
  final DateTime? createdAt;

  factory LessonPrepPhoto.fromMap(Map<String, dynamic> map) => LessonPrepPhoto(
        id: asText(map['id']),
        prepId: asText(map['prep_id']),
        storagePath: asText(map['storage_path']),
        createdAt: asDateOrNull(map['created_at']),
      );
}

/// Admin-recorded attendance for a servant (Sunday school or servant meeting).
class ServantAttendance {
  const ServantAttendance({
    required this.id,
    required this.servantId,
    required this.activityType,
    required this.date,
    required this.recordedBy,
    this.createdAt,
  });

  final String id;
  final String servantId;

  /// 'sunday_school' | 'servant_meeting'
  final String activityType;
  final DateTime date;
  final String recordedBy;
  final DateTime? createdAt;

  factory ServantAttendance.fromMap(Map<String, dynamic> map) =>
      ServantAttendance(
        id: asText(map['id']),
        servantId: asText(map['servant_id']),
        activityType: asText(map['activity_type']),
        date: asDate(map['date']),
        recordedBy: asText(map['recorded_by']),
        createdAt: asDateOrNull(map['created_at']),
      );
}

/// Per-servant stats for a single calendar month (for Excel monthly export).
class ServantMonthlyReport {
  const ServantMonthlyReport({
    required this.servantId,
    required this.servantName,
    required this.sundaySchool,
    required this.servantMeeting,
    required this.prepsCount,
    this.visit = 0,
    this.confession = 0,
  });

  final String servantId;
  final String servantName;
  final int sundaySchool;
  final int servantMeeting;
  final int prepsCount;
  final int visit;
  final int confession;
}

/// Summary data used on the admin servant list.
class ServantActivitySummary {
  const ServantActivitySummary({
    required this.servantId,
    required this.servantName,
    required this.totalPreps,
    required this.pendingPreps,
    required this.sundaySchoolCount,
    required this.servantMeetingCount,
    required this.visitCount,
    required this.confessionCount,
    this.acceptedPreps = 0,
    this.classesCount = 0,
  });

  final String servantId;
  final String servantName;
  final int totalPreps;
  final int pendingPreps;
  final int sundaySchoolCount;
  final int servantMeetingCount;
  final int visitCount;
  final int confessionCount;
  final int acceptedPreps;

  /// Classes served: one for a class servant, none for a خادم عام.
  final int classesCount;

  /// A row of `servant_activity_summary`.
  factory ServantActivitySummary.fromMap(Map<String, dynamic> map) =>
      ServantActivitySummary(
        servantId: asText(map['servant_id']),
        servantName: asText(map['servant_name']),
        totalPreps: asInt(map['preps_total']),
        pendingPreps: asInt(map['preps_pending']),
        acceptedPreps: asInt(map['preps_accepted']),
        sundaySchoolCount: asInt(map['sunday_school']),
        servantMeetingCount: asInt(map['servant_meeting']),
        visitCount: asInt(map['visit']),
        confessionCount: asInt(map['confession']),
        classesCount: asInt(map['classes_count']),
      );

  /// Share of [held] Saturdays for each activity, averaged (0..1): the
  /// "lowest attendance first" order. Null with nothing held yet.
  double? averageRate(int held) => held <= 0
      ? null
      : (sundaySchoolCount +
              servantMeetingCount +
              visitCount +
              confessionCount) /
          (4 * held);

  /// Preps sent out of [held] Saturdays: a class servant prepares every
  /// Saturday; a خادم عام (no class) has no expected number.
  int? expectedPreps(int held) => classesCount > 0 ? held : null;
}

/// «مين غطّى؟»: [substituteServantId] covered [absentServantId]'s class on
/// [date].
class ServantSubstitute {
  const ServantSubstitute({
    required this.id,
    required this.date,
    required this.classId,
    required this.absentServantId,
    required this.substituteServantId,
  });

  final String id;
  final DateTime date;
  final String classId;
  final String absentServantId;
  final String substituteServantId;

  factory ServantSubstitute.fromMap(Map<String, dynamic> m) =>
      ServantSubstitute(
        id: m['id'] as String,
        date: DateTime.parse(m['date'] as String),
        classId: m['class_id'] as String,
        absentServantId: m['absent_servant_id'] as String,
        substituteServantId: m['substitute_servant_id'] as String,
      );
}
