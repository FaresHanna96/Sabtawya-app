import '../../core/utils/app_failure.dart';
import '../models/announcement.dart';
import '../supabase/db.dart';

/// أمين الخدمة's announcements to the servants. Sending goes through
/// `send_announcement`, which writes one bell entry (and push) per recipient;
/// the read counts come from admin-only functions, since each person can read
/// only their own notifications.
class AnnouncementRepository {
  const AnnouncementRepository();

  Future<List<Announcement>> sent() async {
    try {
      final data = await Db.client.rpc('announcements_summary');
      return rows(data).map(Announcement.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Sends it and returns how many people it went to.
  Future<int> send({
    required String title,
    required String body,
    required AnnouncementAudience audience,
    List<String> classIds = const <String>[],
    List<String> servantIds = const <String>[],
    bool includeGeneral = false,
    PollDraft? poll,
  }) async {
    try {
      final result = await Db.client.rpc('send_announcement',
          params: sendParams(
            title: title,
            body: body,
            audience: audience,
            classIds: classIds,
            servantIds: servantIds,
            includeGeneral: includeGeneral,
            poll: poll,
          ));
      final map = result is Map ? result : const <String, dynamic>{};
      return (map['recipients'] as num?)?.toInt() ?? 0;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// The arguments of `send_announcement`. The chosen people and the general
  /// servants switch are sent only for their own audiences, so the other ones
  /// still work on a database that does not have them yet.
  static Map<String, Object> sendParams({
    required String title,
    required String body,
    required AnnouncementAudience audience,
    List<String> classIds = const <String>[],
    List<String> servantIds = const <String>[],
    bool includeGeneral = false,
    PollDraft? poll,
  }) =>
      {
        'p_title': title.trim(),
        'p_body': body.trim(),
        'p_audience': audience.value,
        'p_class_ids':
            audience == AnnouncementAudience.classes ? classIds : <String>[],
        if (audience == AnnouncementAudience.people)
          'p_servant_ids': servantIds,
        if (audience.isByGender && includeGeneral) 'p_include_general': true,
        if (poll != null) ...{
          'p_poll_options': poll.cleaned,
          'p_poll_multi': poll.multi,
          if (poll.closesAt != null)
            'p_poll_closes_at': poll.closesAt!.toUtc().toIso8601String(),
        },
      };

  /// The question of [announcementId] as I see it; null when it has none.
  Future<AnnouncementPoll?> poll(String announcementId) async {
    try {
      final data = await Db.client
          .rpc('announcement_poll', params: {'p_id': announcementId});
      return data is Map
          ? AnnouncementPoll.fromMap(Map<String, dynamic>.from(data))
          : null;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Saves my answer and returns the question with the new counts.
  Future<AnnouncementPoll> answer(
      String announcementId, Set<int> choices) async {
    try {
      final data = await Db.client.rpc('answer_announcement', params: {
        'p_id': announcementId,
        'p_choices': choices.toList()..sort(),
      });
      return AnnouncementPoll.fromMap(Map<String, dynamic>.from(data as Map));
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Admin: everyone the question reached and what they chose.
  Future<List<AnnouncementAnswer>> answers(String announcementId) async {
    try {
      final data = await Db.client.rpc('announcement_answers_summary',
          params: {'p_id': announcementId});
      return rows(data).map(AnnouncementAnswer.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Admin: notifies those who have not answered; returns how many.
  Future<int> remind(String announcementId) async {
    try {
      final data = await Db.client
          .rpc('remind_announcement', params: {'p_id': announcementId});
      return (data as num?)?.toInt() ?? 0;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Everyone who got [announcementId], those who have not read it first.
  Future<List<AnnouncementRead>> reads(String announcementId) async {
    try {
      final data = await Db.client
          .rpc('announcement_reads', params: {'p_id': announcementId});
      return rows(data).map(AnnouncementRead.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Takes it back: also removed from every recipient's bell.
  Future<void> delete(String announcementId) async {
    try {
      await Db.from(Db.tAnnouncements)
          .delete()
          .eq('id', announcementId);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
