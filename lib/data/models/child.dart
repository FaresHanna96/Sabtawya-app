import '../../core/l10n/app_strings.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/map_location.dart';
import 'parsers.dart';

enum Gender {
  boy('boy', AppStrings.boy),
  girl('girl', AppStrings.girl);

  const Gender(this.wire, this.label);

  final String wire;
  final String label;

  static Gender fromWire(dynamic value) => Gender.values.firstWhere(
        (gender) => gender.wire == value?.toString(),
        orElse: () => Gender.boy,
      );

  /// Lenient parsing for Excel import, which may carry Arabic or English.
  static Gender? tryParse(String? raw) {
    final text = raw?.trim().toLowerCase();
    if (text == null || text.isEmpty) return null;

    const boyWords = <String>{
      'boy',
      'b',
      'm',
      'male',
      'ولد',
      'ذكر',
      'اولاد',
      'أولاد'
    };
    const girlWords = <String>{
      'girl',
      'g',
      'f',
      'female',
      'بنت',
      'أنثى',
      'انثى',
      'بنات'
    };

    if (boyWords.contains(text)) return Gender.boy;
    if (girlWords.contains(text)) return Gender.girl;
    return null;
  }
}

/// The single source of truth for a child (مخدوم).
///
/// Attendance records reference `id` only, so editing a name here updates every
/// attendance screen and report at once.
class Child {
  const Child({
    required this.id,
    required this.classId,
    required this.fullName,
    required this.gender,
    required this.isActive,
    this.birthDate,
    this.code,
    this.mobile,
    this.motherName,
    this.motherMobile,
    this.fatherName,
    this.fatherMobile,
    this.confessionFather,
    this.isDeacon = false,
    this.school,
    this.address,
    this.notes,
    this.photoPath,
    this.latitude,
    this.longitude,
    this.lastPhoneVisitDate,
    this.lastPhoneVisitNotes,
    this.lastHomeVisitDate,
    this.lastHomeVisitNotes,
    this.createdAt,
    this.updatedAt,
    this.followServantId,
  });

  final String id;
  final String classId;
  final String fullName;
  final Gender gender;
  final bool isActive;
  final DateTime? birthDate;
  final String? code;
  final String? mobile;
  final String? motherName;
  final String? motherMobile;
  final String? fatherName;
  final String? fatherMobile;
  final String? confessionFather;

  /// شماس: only asked for boys.
  final bool isDeacon;
  final String? school;
  final String? address;
  final String? notes;

  /// Path of the photo inside the `child-photos` bucket, not a URL: the bucket
  /// is private, so a signed URL is minted when the image is displayed.
  final String? photoPath;

  /// Where the child lives on the map; both are set, or neither.
  final double? latitude;
  final double? longitude;
  final DateTime? lastPhoneVisitDate;
  final String? lastPhoneVisitNotes;
  final DateTime? lastHomeVisitDate;
  final String? lastHomeVisitNotes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// الخادم المتابع. Read only here: left out of [toWriteMap], so an edit or
  /// an import never changes it (see FollowRepository.assign).
  final String? followServantId;

  bool get hasPhoto => photoPath != null && photoPath!.isNotEmpty;

  /// The home on the map, or null when none was saved.
  MapLocation? get location => latitude == null ||
          longitude == null ||
          !MapLocation.isValid(latitude!, longitude!)
      ? null
      : MapLocation(latitude!, longitude!);

  /// Completed years, or null when no birth date was recorded.
  int? get ageYears {
    final birth = birthDate;
    if (birth == null) return null;
    final today = DateTime.now();
    var age = today.year - birth.year;
    final hadBirthdayThisYear = today.month > birth.month ||
        (today.month == birth.month && today.day >= birth.day);
    if (!hadBirthdayThisYear) age -= 1;
    return age < 0 ? 0 : age;
  }

  String? get ageLabel {
    final age = ageYears;
    return age == null ? null : '$age ${AppStrings.years}';
  }

  factory Child.fromMap(Map<String, dynamic> map) => Child(
        id: asText(map['id']),
        classId: asText(map['class_id']),
        fullName: asText(map['full_name']),
        gender: Gender.fromWire(map['gender']),
        isActive: asBool(map['is_active'], true),
        birthDate: asDateOrNull(map['birth_date']),
        code: asTextOrNull(map['code']),
        mobile: asTextOrNull(map['mobile']),
        motherName: asTextOrNull(map['mother_name']),
        motherMobile: asTextOrNull(map['mother_mobile']),
        fatherName: asTextOrNull(map['father_name']),
        fatherMobile: asTextOrNull(map['father_mobile']),
        confessionFather: asTextOrNull(map['confession_father']),
        isDeacon: asBool(map['is_deacon']),
        school: asTextOrNull(map['school']),
        address: asTextOrNull(map['address']),
        notes: asTextOrNull(map['notes']),
        photoPath: asTextOrNull(map['photo_path']),
        latitude: map['latitude'] == null ? null : asDouble(map['latitude']),
        longitude: map['longitude'] == null ? null : asDouble(map['longitude']),
        lastPhoneVisitDate: asDateOrNull(map['last_phone_visit_date']),
        lastPhoneVisitNotes: asTextOrNull(map['last_phone_visit_notes']),
        lastHomeVisitDate: asDateOrNull(map['last_home_visit_date']),
        lastHomeVisitNotes: asTextOrNull(map['last_home_visit_notes']),
        createdAt: asDateOrNull(map['created_at']),
        updatedAt: asDateOrNull(map['updated_at']),
        followServantId: asTextOrNull(map['follow_servant_id']),
      );

  /// Columns the client is allowed to write. Audit columns are left to the
  /// database triggers, and `photo_path` to [ChildRepository.setPhoto], so an
  /// edit or an Excel import can never blank out a photo by omission.
  Map<String, dynamic> toWriteMap() => <String, dynamic>{
        'class_id': classId,
        'full_name': fullName.trim(),
        'gender': gender.wire,
        'is_active': isActive,
        'birth_date':
            birthDate == null ? null : AppDateUtils.toIsoDate(birthDate!),
        'mobile': _nullIfBlank(mobile),
        'mother_name': _nullIfBlank(motherName),
        'mother_mobile': _nullIfBlank(motherMobile),
        'father_name': _nullIfBlank(fatherName),
        'father_mobile': _nullIfBlank(fatherMobile),
        'confession_father': _nullIfBlank(confessionFather),
        'is_deacon': gender == Gender.boy && isDeacon,
        'school': _nullIfBlank(school),
        'address': _nullIfBlank(address),
        'notes': _nullIfBlank(notes),
        // Both or neither: a half place is no place.
        'latitude': location?.latitude,
        'longitude': location?.longitude,
        'last_phone_visit_date': lastPhoneVisitDate == null
            ? null
            : AppDateUtils.toIsoDate(lastPhoneVisitDate!),
        'last_phone_visit_notes': _nullIfBlank(lastPhoneVisitNotes),
        'last_home_visit_date': lastHomeVisitDate == null
            ? null
            : AppDateUtils.toIsoDate(lastHomeVisitDate!),
        'last_home_visit_notes': _nullIfBlank(lastHomeVisitNotes),
      };

  static String? _nullIfBlank(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  Child copyWith({
    String? id,
    String? classId,
    String? fullName,
    Gender? gender,
    bool? isActive,
    DateTime? birthDate,
    String? code,
    String? mobile,
    String? motherName,
    String? motherMobile,
    String? fatherName,
    String? fatherMobile,
    String? confessionFather,
    bool? isDeacon,
    String? school,
    String? address,
    String? notes,
    String? photoPath,
    bool clearPhoto = false,
    MapLocation? location,
    bool clearLocation = false,
  }) =>
      Child(
        id: id ?? this.id,
        classId: classId ?? this.classId,
        fullName: fullName ?? this.fullName,
        gender: gender ?? this.gender,
        isActive: isActive ?? this.isActive,
        birthDate: birthDate ?? this.birthDate,
        code: code ?? this.code,
        mobile: mobile ?? this.mobile,
        motherName: motherName ?? this.motherName,
        motherMobile: motherMobile ?? this.motherMobile,
        fatherName: fatherName ?? this.fatherName,
        fatherMobile: fatherMobile ?? this.fatherMobile,
        confessionFather: confessionFather ?? this.confessionFather,
        isDeacon: isDeacon ?? this.isDeacon,
        school: school ?? this.school,
        address: address ?? this.address,
        notes: notes ?? this.notes,
        photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
        latitude: clearLocation ? null : (location?.latitude ?? latitude),
        longitude: clearLocation ? null : (location?.longitude ?? longitude),
        lastPhoneVisitDate: lastPhoneVisitDate,
        lastPhoneVisitNotes: lastPhoneVisitNotes,
        lastHomeVisitDate: lastHomeVisitDate,
        lastHomeVisitNotes: lastHomeVisitNotes,
        createdAt: createdAt,
        updatedAt: updatedAt,
        followServantId: followServantId,
      );

  /// Returns a copy with the visit fields replaced. All four are required so
  /// callers can never accidentally keep a stale date when clearing notes.
  Child withVisits({
    required DateTime? phoneVisitDate,
    required String? phoneVisitNotes,
    required DateTime? homeVisitDate,
    required String? homeVisitNotes,
  }) =>
      Child(
        id: id,
        classId: classId,
        fullName: fullName,
        gender: gender,
        isActive: isActive,
        birthDate: birthDate,
        code: code,
        mobile: mobile,
        motherName: motherName,
        motherMobile: motherMobile,
        fatherName: fatherName,
        fatherMobile: fatherMobile,
        confessionFather: confessionFather,
        isDeacon: isDeacon,
        school: school,
        address: address,
        notes: notes,
        photoPath: photoPath,
        latitude: latitude,
        longitude: longitude,
        lastPhoneVisitDate: phoneVisitDate,
        lastPhoneVisitNotes: phoneVisitNotes,
        lastHomeVisitDate: homeVisitDate,
        lastHomeVisitNotes: homeVisitNotes,
        createdAt: createdAt,
        updatedAt: updatedAt,
        followServantId: followServantId,
      );

  static Child empty(String classId) => Child(
        id: '',
        classId: classId,
        fullName: '',
        gender: Gender.boy,
        isActive: true,
      );

  /// Whether [query] is this child's whole code: "c221" or "221" for C221,
  /// never a part of it ("c22").
  bool matchesCode(String query) {
    final own = ArabicSort.key(code ?? '');
    if (own.isEmpty) return false;
    final q = ArabicSort.key(query);
    return q == own || q == own.replaceFirst(RegExp(r'^\D+'), '');
  }

  /// Whether [query] is the child's code ([matchesCode]) or is found in the
  /// name, mobile, parents, father of confession or school. Letter variants
  /// match each other
  /// (أ إ آ / ا, ة / ه, ى / ي) and diacritics are ignored, so "احمد" finds
  /// "أحمد"; a query that is a number also matches the mobile with or without
  /// the leading 0 / spaces. Digits next to letters (a code, "c221") are never
  /// read as part of a phone number.
  bool matches(String query) {
    final q = ArabicSort.key(query);
    if (q.isEmpty) return true;
    bool has(String? text) => text != null && ArabicSort.key(text).contains(q);
    final isNumber = RegExp(r'^[\d\s()+-]+$').hasMatch(query);
    final digits = isNumber ? query.replaceAll(RegExp(r'\D'), '') : '';
    bool phone(String? number) =>
        digits.length >= 3 &&
        number != null &&
        number.replaceAll(RegExp(r'\D'), '').contains(digits);
    return has(fullName) ||
        matchesCode(query) ||
        phone(mobile) ||
        has(mobile) ||
        has(motherName) ||
        has(fatherName) ||
        has(confessionFather) ||
        has(school);
  }
}

/// A birthday gift marked received: who marked it, and when.
class BirthdayGift {
  const BirthdayGift({this.giverName, this.givenAt});

  factory BirthdayGift.fromMap(Map<String, dynamic> map) => BirthdayGift(
        giverName: (map['giver'] as Map?)?['full_name'] as String?,
        givenAt: DateTime.tryParse('${map['given_at']}')?.toLocal(),
      );

  /// Null when that account was removed or the reader may not see it, and
  /// for a mark still waiting to be sent.
  final String? giverName;
  final DateTime? givenAt;
}

/// One entry in the pastoral visit log for a child.
class ChildVisitLog {
  const ChildVisitLog({
    required this.id,
    required this.childId,
    required this.visitType,
    required this.visitDate,
    this.notes,
    required this.createdAt,
    this.recordedBy,
    this.recorderName,
  });

  final String id;
  final String childId;

  /// Name of the servant who wrote the entry, when the query joined it and the
  /// reader is allowed to see that profile (null otherwise).
  final String? recorderName;

  /// The servant who wrote the entry (null when that account was removed).
  final String? recordedBy;

  static const phone = 'phone';
  static const whatsapp = 'whatsapp';
  static const home = 'home';

  /// [phone], [whatsapp] or [home].
  final String visitType;
  final DateTime visitDate;
  final String? notes;
  final DateTime createdAt;

  bool get isPhone => visitType == phone;
  bool get isWhatsApp => visitType == whatsapp;

  /// A call or a WhatsApp message: both are kept on the child as the last
  /// "phone" follow-up, which only a home visit does not touch.
  bool get isRemote => isRemoteType(visitType);

  static bool isRemoteType(String type) => type != home;

  factory ChildVisitLog.fromMap(Map<String, dynamic> map) => ChildVisitLog(
        id: asText(map['id']),
        childId: asText(map['child_id']),
        visitType: asText(map['visit_type'], 'phone'),
        visitDate: asDate(map['visit_date']),
        notes: asTextOrNull(map['notes']),
        createdAt: asDate(map['created_at']),
        recordedBy: asTextOrNull(map['recorded_by']),
        recorderName: map['recorder'] is Map
            ? asTextOrNull((map['recorder'] as Map)['full_name'])
            : null,
      );
}

/// One line of a child's change history: who did what, and when.
class ChildChange {
  const ChildChange({
    required this.createdAt,
    required this.action,
    required this.entity,
    this.id,
    this.actorName,
    this.changed = const <String>[],
    this.values = const <String, ({Object? before, Object? after})>{},
  });

  final DateTime createdAt;

  /// The activity-log entry, used to undo it (null for older callers).
  final int? id;

  /// What each edited field was and became (only entries made after the
  /// values were recorded have them; visit fields are never in here).
  final Map<String, ({Object? before, Object? after})> values;

  /// Column names an edit touched (only entries made since 1.0.31 have them).
  final List<String> changed;

  /// 'insert' or 'update'.
  final String action;

  /// 'children' (the profile) or 'attendance_records' (a Saturday's marks).
  final String entity;
  final String? actorName;

  bool get isAttendance => entity == 'attendance_records';

  factory ChildChange.fromMap(Map<String, dynamic> map) => ChildChange(
        id: map['id'] is num ? (map['id'] as num).toInt() : null,
        createdAt: asDate(map['created_at']),
        action: asText(map['action']),
        entity: asText(map['entity']),
        actorName: asTextOrNull(map['actor_name']),
        changed: map['changed'] is List
            ? (map['changed'] as List).map((e) => '$e').toList()
            : const <String>[],
        values: map['changes'] is Map
            ? {
                for (final e in (map['changes'] as Map).entries)
                  if (e.value is Map)
                    '${e.key}': (
                      before: (e.value as Map)['old'],
                      after: (e.value as Map)['new'],
                    ),
              }
            : const <String, ({Object? before, Object? after})>{},
      );
}

/// A registered child that looks like one being added: what
/// `similar_children` returns (name, class and why it matched, nothing else).
class SimilarChild {
  const SimilarChild({
    required this.key,
    required this.childId,
    required this.fullName,
    required this.classId,
    required this.className,
    required this.isActive,
    required this.reason,
  });

  /// Which candidate it answers (a row number for the import, '' for the form).
  final String key;
  final String childId;
  final String fullName;
  final String classId;
  final String className;
  final bool isActive;

  /// 'same_name' | 'same_first_and_father' | 'same_first_and_phone'.
  final String reason;

  factory SimilarChild.fromMap(Map<String, dynamic> map) => SimilarChild(
        key: asText(map['key']),
        childId: asText(map['child_id']),
        fullName: asText(map['full_name']),
        classId: asText(map['class_id']),
        className: asText(map['class_name']),
        isActive: asBool(map['is_active'], true),
        reason: asText(map['reason']),
      );
}

/// One child to look for in `similar_children`.
class SimilarQuery {
  const SimilarQuery({
    required this.key,
    required this.name,
    this.mobiles = const <String?>[],
    this.excludeId,
  });

  final String key;
  final String name;
  final List<String?> mobiles;
  final String? excludeId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'name': name,
        'mobiles': [
          for (final m in mobiles)
            if (m != null && m.trim().isNotEmpty) m.trim(),
        ],
        'exclude_id': excludeId,
      };
}
