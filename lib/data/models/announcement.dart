import '../../core/l10n/app_strings.dart';
import 'parsers.dart';

/// Who an announcement goes to.
enum AnnouncementAudience {
  all('all', AppStrings.audienceAll, AppStrings.audienceAllHint),
  servants(
      'servants', AppStrings.audienceServants, AppStrings.audienceServantsHint),
  general(
      'general', AppStrings.audienceGeneral, AppStrings.audienceGeneralHint),
  boys('boys', AppStrings.audienceBoys, AppStrings.audienceBoysHint),
  girls('girls', AppStrings.audienceGirls, AppStrings.audienceGirlsHint),
  classes(
      'classes', AppStrings.audienceClasses, AppStrings.audienceClassesHint),
  people('people', AppStrings.audiencePeople, AppStrings.audiencePeopleHint);

  const AnnouncementAudience(this.value, this.label, this.hint);

  final String value;
  final String label;

  /// One line under the label when choosing.
  final String hint;

  /// Chosen by the account's gender; general servants are added only when the
  /// sender says so.
  bool get isByGender => this == boys || this == girls;

  static AnnouncementAudience parse(String value) => values.firstWhere(
        (a) => a.value == value,
        orElse: () => AnnouncementAudience.all,
      );
}

/// One sent announcement, as the admin's list shows it.
class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.audience,
    required this.classNames,
    required this.createdAt,
    required this.recipients,
    required this.readCount,
    this.senderName,
    this.servantNames = const <String>[],
    this.includeGeneral = false,
  });

  final String id;
  final String title;
  final String body;
  final AnnouncementAudience audience;
  final List<String> classNames;

  /// The servants chosen by name (audience `people`).
  final List<String> servantNames;

  /// Whether general servants got a boys' / girls' announcement too.
  final bool includeGeneral;
  final String? senderName;
  final DateTime createdAt;
  final int recipients;
  final int readCount;

  String get audienceLabel => describe(
        audience,
        classNames: classNames,
        servantNames: servantNames,
        includeGeneral: includeGeneral,
      );

  /// "كل الخدام" / "خدام البنات ومعاهم الخدام العامين" / "3 بنات، 4 بنات" /
  /// "مينا، مريم و3 غيرهم". Used before sending and in the sent list.
  static String describe(
    AnnouncementAudience audience, {
    List<String> classNames = const <String>[],
    List<String> servantNames = const <String>[],
    bool includeGeneral = false,
  }) =>
      switch (audience) {
        AnnouncementAudience.classes when classNames.isNotEmpty =>
          classNames.join('، '),
        AnnouncementAudience.people when servantNames.isNotEmpty =>
          namesSummary(servantNames),
        _ when audience.isByGender && includeGeneral =>
          AppStrings.withGeneral(audience.label),
        _ => audience.label,
      };

  /// Up to three names, then how many more: "أ، ب، ج و2 غيرهم".
  static String namesSummary(List<String> names) => names.length <= 3
      ? names.join('، ')
      : '${names.take(3).join('، ')} ${AppStrings.andOthers(names.length - 3)}';

  factory Announcement.fromMap(Map<String, dynamic> map) => Announcement(
        id: asText(map['id']),
        title: asText(map['title']),
        body: asText(map['body']),
        audience: AnnouncementAudience.parse(asText(map['audience'])),
        classNames: map['class_names'] is List
            ? [for (final n in map['class_names'] as List) '$n']
            : const <String>[],
        servantNames: map['servant_names'] is List
            ? [for (final n in map['servant_names'] as List) '$n']
            : const <String>[],
        includeGeneral: map['include_general'] == true,
        senderName: asTextOrNull(map['sender_name']),
        createdAt: asDate(map['created_at']).toLocal(),
        recipients: asInt(map['recipients']),
        readCount: asInt(map['read_count']),
      );
}

/// One recipient of an announcement and when they read it.
class AnnouncementRead {
  const AnnouncementRead({
    required this.userId,
    required this.fullName,
    this.mobile,
    this.readAt,
  });

  final String userId;
  final String fullName;
  final String? mobile;
  final DateTime? readAt;

  bool get isRead => readAt != null;

  factory AnnouncementRead.fromMap(Map<String, dynamic> map) =>
      AnnouncementRead(
        userId: asText(map['user_id']),
        fullName: asText(map['full_name']),
        mobile: asTextOrNull(map['mobile']),
        readAt: asDateOrNull(map['read_at'])?.toLocal(),
      );
}
