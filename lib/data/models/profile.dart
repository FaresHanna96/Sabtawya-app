import '../../core/l10n/app_strings.dart';
import 'child.dart';
import 'parsers.dart';

/// What an account may do.
///
/// Only two, because خادم and خادمة are the same permissions with different
/// wording; the difference is [Profile.gender], not the role.
enum AppRole {
  admin('admin', AppStrings.roleAdmin),
  servant('servant', AppStrings.roleServant),
  generalServant('general_servant', AppStrings.roleGeneralServant);

  const AppRole(this.wire, this.label);

  final String wire;
  final String label;

  /// أمين الخدمة, or خادم / خادمة according to [gender].
  String labelFor(Gender? gender) {
    if (this == AppRole.admin) return AppStrings.roleAdmin;
    if (this == AppRole.generalServant) return AppStrings.roleGeneralServant;
    return gender == Gender.girl
        ? AppStrings.roleServantFemale
        : AppStrings.roleServant;
  }

  static AppRole fromWire(dynamic value) => AppRole.values.firstWhere(
        (role) => role.wire == value?.toString(),
        orElse: () => AppRole.servant,
      );
}

/// An extra right of a خادم عام that أمين الخدمة switches on for one خادم, who
/// keeps their class. Some bring [viewAllClasses] with them ([needsViewAll]).
enum ServantPermission {
  viewAllClasses('view_all_classes', AppStrings.permissionViewAll,
      AppStrings.permissionViewAllHint),
  attendanceAll('attendance_all', AppStrings.permissionAttendance,
      AppStrings.permissionAttendanceHint),
  competitions('competitions', AppStrings.permissionCompetitions,
      AppStrings.permissionCompetitionsHint),
  eventsAll('events_all', AppStrings.permissionEvents,
      AppStrings.permissionEventsHint),
  eventsCreate('events_create', AppStrings.permissionCreateEvent,
      AppStrings.permissionCreateEventHint),
  tayioFairs('tayio_fairs', AppStrings.permissionTayioFairs,
      AppStrings.permissionTayioFairsHint),
  birthdaysAll('birthdays_all', AppStrings.permissionBirthdays,
      AppStrings.permissionBirthdaysHint);

  const ServantPermission(this.wire, this.label, this.hint);

  /// Whether it works on other classes' children, so comes with «كل الفصول».
  bool get needsViewAll =>
      this == attendanceAll ||
      this == competitions ||
      this == eventsAll ||
      this == tayioFairs ||
      this == birthdaysAll;

  final String wire;
  final String label;
  final String hint;

  /// The ones this app knows among the stored keys.
  static Set<ServantPermission> fromWire(dynamic value) {
    final keys = value is List ? value.map(asText).toSet() : const <String>{};
    return {
      for (final p in ServantPermission.values)
        if (keys.contains(p.wire)) p,
    };
  }
}

/// [current] with [p] switched [on] or off, keeping «كل الفصول» consistent.
Set<ServantPermission> togglePermission(
  Set<ServantPermission> current,
  ServantPermission p,
  bool on,
) {
  if (on) {
    return {
      ...current,
      if (p.needsViewAll) ServantPermission.viewAllClasses,
      p,
    };
  }
  return {
    for (final other in current)
      if (other != p &&
          !(p == ServantPermission.viewAllClasses && other.needsViewAll))
        other,
  };
}

class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    required this.role,
    required this.isActive,
    this.isHidden = false,
    this.email,
    this.mobile,
    this.gender,
    this.birthDate,
    this.createdAt,
    this.rejectedAt,
    this.permissions = const <ServantPermission>{},
  });

  final String id;
  final String fullName;
  final AppRole role;
  final bool isActive;

  /// Extra rights of a خادم; other roles have none.
  final Set<ServantPermission> permissions;

  /// Left out of the servants lists (e.g. a test account); still signs in.
  final bool isHidden;
  final String? email;
  final String? mobile;

  /// Only wording: خادم or خادمة. Null for an account that never said.
  final Gender? gender;
  final DateTime? birthDate;
  final DateTime? createdAt;

  /// Set when an admin refused the sign-up request.
  final DateTime? rejectedAt;

  bool get isAdmin => role == AppRole.admin;
  bool get isGeneralServant => role == AppRole.generalServant;

  bool get isRejected => rejectedAt != null;

  String get roleLabel => role.labelFor(gender);

  factory Profile.fromMap(Map<String, dynamic> map) => Profile(
        id: asText(map['id']),
        fullName: asText(map['full_name'], AppStrings.unknown),
        role: AppRole.fromWire(map['role']),
        isActive: asBool(map['is_active'], true),
        isHidden: asBool(map['is_hidden'], false),
        email: asTextOrNull(map['email']),
        mobile: asTextOrNull(map['mobile']),
        gender: Gender.tryParse(map['gender']),
        birthDate: asDateOrNull(map['birth_date']),
        createdAt: asDateOrNull(map['created_at']),
        rejectedAt: asDateOrNull(map['rejected_at']),
        permissions: ServantPermission.fromWire(map['permissions']),
      );
}

/// A row of `servant_directory()`: just enough to call or message a servant.
class ServantContact {
  const ServantContact({
    required this.id,
    required this.fullName,
    required this.role,
    required this.classNames,
    this.mobile,
    this.gender,
  });

  final String id;
  final String fullName;
  final AppRole role;
  final List<String> classNames;
  final String? mobile;
  final Gender? gender;

  String get roleLabel => role.labelFor(gender);

  factory ServantContact.fromMap(Map<String, dynamic> map) => ServantContact(
        id: asText(map['id']),
        fullName: asText(map['full_name'], AppStrings.unknown),
        role: AppRole.fromWire(map['role']),
        classNames: (map['class_names'] as List<dynamic>? ?? const <dynamic>[])
            .map(asText)
            .where((n) => n.isNotEmpty)
            .toList(),
        mobile: asTextOrNull(map['mobile']),
        gender: Gender.tryParse(map['gender']),
      );
}

/// A row of `v_pending_servants`: a sign-up waiting for the admin's decision.
class PendingServant {
  const PendingServant({
    required this.id,
    required this.fullName,
    required this.requestedAt,
    this.email,
    this.mobile,
    this.gender,
    this.role = AppRole.servant,
  });

  final String id;
  final String fullName;
  final DateTime requestedAt;
  final String? email;
  final String? mobile;
  final Gender? gender;
  final AppRole role;

  String get roleLabel => role.labelFor(gender);

  factory PendingServant.fromMap(Map<String, dynamic> map) => PendingServant(
        id: asText(map['id']),
        fullName: asText(map['full_name'], AppStrings.unknown),
        requestedAt: asDate(map['created_at']),
        email: asTextOrNull(map['email']),
        mobile: asTextOrNull(map['mobile']),
        gender: Gender.tryParse(map['gender']),
        role: AppRole.fromWire(map['role']),
      );
}

/// An admin-created invite. The servant's account is activated and assigned to
/// its classes automatically when they sign up with this email.
class ServantInvite {
  const ServantInvite({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.classIds,
    this.mobile,
    this.createdAt,
    this.acceptedAt,
  });

  final String id;
  final String email;
  final String fullName;
  final AppRole role;
  final List<String> classIds;
  final String? mobile;
  final DateTime? createdAt;
  final DateTime? acceptedAt;

  bool get isPending => acceptedAt == null;

  factory ServantInvite.fromMap(Map<String, dynamic> map) => ServantInvite(
        id: asText(map['id']),
        email: asText(map['email']),
        fullName: asText(map['full_name']),
        role: AppRole.fromWire(map['role']),
        classIds: (map['class_ids'] as List<dynamic>? ?? const <dynamic>[])
            .map(asText)
            .where((id) => id.isNotEmpty)
            .toList(),
        mobile: asTextOrNull(map['mobile']),
        createdAt: asDateOrNull(map['created_at']),
        acceptedAt: asDateOrNull(map['accepted_at']),
      );
}

/// A row of `v_class_servants`: one servant attached to one class.
class ClassServant {
  const ClassServant({
    required this.assignmentId,
    required this.classId,
    required this.className,
    required this.servantId,
    required this.servantName,
    required this.servantIsActive,
    this.servantEmail,
    this.servantMobile,
  });

  final String assignmentId;
  final String classId;
  final String className;
  final String servantId;
  final String servantName;
  final bool servantIsActive;
  final String? servantEmail;
  final String? servantMobile;

  factory ClassServant.fromMap(Map<String, dynamic> map) => ClassServant(
        assignmentId: asText(map['assignment_id']),
        classId: asText(map['class_id']),
        className: asText(map['class_name']),
        servantId: asText(map['servant_id']),
        servantName: asText(map['servant_name'], AppStrings.unknown),
        servantIsActive: asBool(map['servant_is_active'], true),
        servantEmail: asTextOrNull(map['servant_email']),
        servantMobile: asTextOrNull(map['servant_mobile']),
      );
}

/// A row of `servant_details`: the data only أمين الخدمة may see.
class ServantDetails {
  const ServantDetails({
    required this.profileId,
    this.address,
    this.confessor,
    this.occupation,
  });

  final String profileId;
  final String? address;
  final String? confessor;
  final String? occupation;

  bool get isEmpty =>
      address == null && confessor == null && occupation == null;

  factory ServantDetails.fromMap(Map<String, dynamic> map) => ServantDetails(
        profileId: asText(map['profile_id']),
        address: asTextOrNull(map['address']),
        confessor: asTextOrNull(map['confessor']),
        occupation: asTextOrNull(map['occupation']),
      );
}
