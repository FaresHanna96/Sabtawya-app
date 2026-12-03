import 'parsers.dart';

/// One job on one Saturday; [servantId] is null while nobody is filled in.
class DutyJob {
  const DutyJob({
    required this.roleId,
    required this.role,
    this.className,
    this.servantId,
    this.servant,
    this.turnServantId,
    this.edited = false,
  });

  final String roleId;
  final String role;

  /// Null for a job of الخدمة كلها.
  final String? className;
  final String? servantId;
  final String? servant;

  /// Whose turn it was, when the name was changed by hand.
  final String? turnServantId;
  final bool edited;

  String get title => className == null ? role : '$role • $className';

  factory DutyJob.fromMap(Map<String, dynamic> map) => DutyJob(
        roleId: '${map['role_id']}',
        role: '${map['role'] ?? ''}',
        className: map['class_name'] as String?,
        servantId: map['servant_id'] as String?,
        servant: map['servant'] as String?,
        turnServantId: map['turn_servant_id'] as String?,
        edited: map['edited'] == true,
      );
}

/// A Saturday of the roster; a holiday or نشاط has no jobs.
class DutyDay {
  const DutyDay({
    required this.date,
    this.isBreak = false,
    this.jobs = const <DutyJob>[],
  });

  final DateTime date;
  final bool isBreak;
  final List<DutyJob> jobs;

  factory DutyDay.fromMap(Map<String, dynamic> map) => DutyDay(
        date: asDate(map['date']),
        isBreak: map['is_break'] == true,
        jobs: [
          for (final j in (map['jobs'] as List<dynamic>? ?? const []))
            DutyJob.fromMap(j as Map<String, dynamic>),
        ],
      );
}

/// A job as the admin edits it, with its servants in turn order.
class DutyRole {
  const DutyRole({
    required this.id,
    required this.name,
    this.classId,
    this.servantIds = const <String>[],
  });

  final String id;
  final String name;
  final String? classId;
  final List<String> servantIds;

  factory DutyRole.fromMap(Map<String, dynamic> map) {
    final members = [
      for (final m in (map['duty_role_members'] as List<dynamic>? ?? const []))
        m as Map<String, dynamic>,
    ]..sort((a, b) => (a['sort'] as int).compareTo(b['sort'] as int));
    return DutyRole(
      id: '${map['id']}',
      name: '${map['name'] ?? ''}',
      classId: map['class_id'] as String?,
      servantIds: [for (final m in members) '${m['servant_id']}'],
    );
  }
}
