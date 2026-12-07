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
    this.pollOptions = const <String>[],
    this.pollClosesAt,
    this.answeredCount = 0,
    this.pollCounts = const <int>[],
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

  /// The choices of its question; empty when it has none.
  final List<String> pollOptions;
  final DateTime? pollClosesAt;
  final int answeredCount;

  /// How many chose each of [pollOptions]; empty from an older database.
  final List<int> pollCounts;

  bool get hasPoll => pollOptions.isNotEmpty;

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
        pollOptions: map['poll_options'] is List
            ? [for (final o in map['poll_options'] as List) '$o']
            : const <String>[],
        pollClosesAt: asDateOrNull(map['poll_closes_at'])?.toLocal(),
        answeredCount: asInt(map['answered_count']),
        pollCounts: map['poll_counts'] is List
            ? [for (final c in map['poll_counts'] as List) asInt(c)]
            : const <int>[],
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

/// The question of an announcement being written.
class PollDraft {
  const PollDraft({
    required this.options,
    this.multi = false,
    this.closesAt,
  });

  static const minOptions = 2;
  static const maxOptions = 6;

  final List<String> options;
  final bool multi;
  final DateTime? closesAt;

  /// The choices as they are sent: trimmed, empty ones dropped.
  List<String> get cleaned => [
        for (final o in options)
          if (o.trim().isNotEmpty) o.trim(),
      ];

  /// Why it cannot be sent, or null.
  String? problem({DateTime? now}) {
    final list = cleaned;
    if (list.length < minOptions) return AppStrings.pollNeedsChoices;
    if (list.toSet().length != list.length) return AppStrings.pollRepeated;
    final closes = closesAt;
    if (closes != null && !closes.isAfter(now ?? DateTime.now())) {
      return AppStrings.pollClosesInPast;
    }
    return null;
  }
}

/// A question as the person answering sees it: their choice and the counts.
class AnnouncementPoll {
  const AnnouncementPoll({
    required this.options,
    required this.multi,
    required this.mine,
    required this.counts,
    this.closesAt,
    this.closed = false,
  });

  final List<String> options;
  final bool multi;

  /// The positions in [options] this person chose.
  final Set<int> mine;

  /// How many chose each of [options].
  final List<int> counts;
  final DateTime? closesAt;
  final bool closed;

  /// What tapping choice [i] sends, or null when nothing would change.
  Set<int>? tapped(int i) {
    if (closed) return null;
    if (!multi) return mine.contains(i) ? null : {i};
    final next = {...mine};
    if (!next.remove(i)) next.add(i);
    return next.isEmpty ? null : next;
  }

  factory AnnouncementPoll.fromMap(Map<String, dynamic> map) {
    final options = [for (final o in map['options'] as List? ?? const []) '$o'];
    final counts = map['counts'] as List? ?? const [];
    return AnnouncementPoll(
      options: options,
      multi: map['multi'] == true,
      mine: {for (final c in map['mine'] as List? ?? const []) asInt(c)},
      counts: [
        for (var i = 0; i < options.length; i++)
          i < counts.length ? asInt(counts[i]) : 0,
      ],
      closesAt: asDateOrNull(map['closes_at'])?.toLocal(),
      closed: map['closed'] == true,
    );
  }
}

/// One person a question reached, and what they chose (nothing = not yet).
class AnnouncementAnswer {
  const AnnouncementAnswer({
    required this.userId,
    required this.fullName,
    this.choices = const <int>{},
  });

  final String userId;
  final String fullName;
  final Set<int> choices;

  bool get answered => choices.isNotEmpty;

  factory AnnouncementAnswer.fromMap(Map<String, dynamic> map) =>
      AnnouncementAnswer(
        userId: asText(map['user_id']),
        fullName: asText(map['full_name']),
        choices: {
          for (final c in map['choices'] as List? ?? const []) asInt(c)
        },
      );
}
