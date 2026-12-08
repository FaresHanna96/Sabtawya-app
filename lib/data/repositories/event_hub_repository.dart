import 'package:image_picker/image_picker.dart';

import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../models/event_hub.dart';
import '../models/servant_activity.dart';
import '../services/photo_service.dart';
import '../supabase/db.dart';

/// Reads and writes the hub of an activity: its jobs, its leader and the
/// numbers of the overview. Every write is a database function, which also
/// tells the right people.
class EventHubRepository {
  const EventHubRepository();

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> _rpc(String name, Map<String, dynamic> params) =>
      _guard(() async {
        await Db.client.rpc(name, params: params);
      });

  // ------------------------------------------------------------------ jobs

  Future<List<EventResponsibility>> responsibilities(String eventId) =>
      _guard(() async {
        final data =
            await Db.client.rpc('event_job_list', params: {'p_event': eventId});
        return [
          for (final m in (data as List? ?? const []))
            EventResponsibility.fromMap(Map<String, dynamic>.from(m as Map)),
        ];
      });

  /// The servants a job can be given or handed to.
  Future<List<HubServant>> servants() => _guard(() async {
        final data = await Db.client.rpc('hub_servants');
        return [
          for (final m in rows(data))
            (id: m['id'] as String, name: m['name'] as String),
        ];
      });

  Future<String> assign({
    required String eventId,
    required String title,
    required String? note,
    required DateTime? due,
    required List<String> servantIds,
  }) =>
      _guard(() async {
        final id = await Db.client.rpc('assign_responsibility', params: {
          'p_event': eventId,
          'p_title': title,
          'p_note': note,
          'p_due': due == null ? null : AppDateUtils.toIsoDate(due),
          'p_servants': servantIds,
        });
        return id as String;
      });

  /// A servant adds a job for themself.
  Future<String> addOwn({
    required String eventId,
    required String title,
    DateTime? due,
  }) =>
      _guard(() async {
        final id = await Db.client.rpc('add_own_responsibility', params: {
          'p_event': eventId,
          'p_title': title,
          'p_due': due == null ? null : AppDateUtils.toIsoDate(due),
        });
        return id as String;
      });

  Future<void> setState(String id, ResponsibilityState state) =>
      _rpc('set_responsibility_state', {'p_id': id, 'p_state': state.wire});

  Future<void> saveNote(String id, String note) =>
      _rpc('save_responsibility_note', {'p_id': id, 'p_note': note});

  Future<void> handOver(String id, String toServantId,
          {required bool asHelper}) =>
      _rpc('hand_over_responsibility', {
        'p_id': id,
        'p_to': toServantId,
        'p_mode': asHelper ? 'helper' : 'transfer',
      });

  /// Admin: sets exactly who is on a job (empty leaves it with no one).
  Future<void> setAssignees(String id, List<String> servantIds) => _rpc(
      'set_responsibility_assignees', {'p_id': id, 'p_servants': servantIds});

  Future<void> remove(String id) => _rpc('remove_responsibility', {'p_id': id});

  // ------------------------------------------------------------- checklist

  Future<void> addItem(String responsibilityId, String text, int position) =>
      _guard(() async {
        await Db.from(Db.tEventResponsibilityItems).insert({
          'responsibility_id': responsibilityId,
          'text': text,
          'position': position,
        });
      });

  Future<void> toggleItem(String itemId, bool done) => _guard(() async {
        await Db.from(Db.tEventResponsibilityItems)
            .update({'done': done}).eq('id', itemId);
      });

  Future<void> deleteItem(String itemId) => _guard(() async {
        await Db.from(Db.tEventResponsibilityItems).delete().eq('id', itemId);
      });

  /// Gives a line to a servant (null takes it back). One not on the job joins
  /// it, so they see and tick the line.
  Future<void> setItemServant(String itemId, String? servantId) =>
      _rpc('set_job_item_servant', {'p_item': itemId, 'p_servant': servantId});

  // ---------------------------------------------------------------- leader

  /// Admin: names the servant who leads the activity (null clears it).
  Future<void> setLeader(String eventId, String? servantId) =>
      _rpc('set_event_leader', {'p_event': eventId, 'p_servant': servantId});

  // --------------------------------------------------------------- summary

  /// The numbers of every recent or coming activity, by activity id.
  Future<Map<String, EventHubSummary>> summaries() => _guard(() async {
        final data = await Db.client.rpc('event_hub_summaries');
        final map = Map<String, dynamic>.from(data as Map? ?? const {});
        return {
          for (final e in map.entries)
            e.key: EventHubSummary.fromMap(
                Map<String, dynamic>.from(e.value as Map)),
        };
      });

  Future<EventHubSummary> summary(String eventId) => _guard(() async {
        final data = await Db.client
            .rpc('event_hub_summary', params: {'p_event': eventId});
        if (data is! Map) return const EventHubSummary();
        final map = Map<String, dynamic>.from(data);
        try {
          final buses = await Db.client
              .rpc('event_bus_state', params: {'p_event': eventId});
          if (buses is Map) map.addAll(Map<String, dynamic>.from(buses));
        } catch (_) {
          // An older server has no buses: the step then shows none.
        }
        return EventHubSummary.fromMap(map);
      });

  // ------------------------------------------------------------------ buses

  /// «توزيع الأتوبيسات»: the buses and the classes to put on them.
  Future<EventBusPlan> buses(String eventId) => _guard(() async {
        final data =
            await Db.client.rpc('event_bus_list', params: {'p_event': eventId});
        return data is Map
            ? EventBusPlan.fromMap(Map<String, dynamic>.from(data))
            : const EventBusPlan();
      });

  Future<void> setBusCount(String eventId, int count) =>
      _rpc('set_event_bus_count', {'p_event': eventId, 'p_count': count});

  Future<void> setBusLeader(String busId, String? servantId) =>
      _rpc('set_event_bus_leader', {'p_bus': busId, 'p_servant': servantId});

  Future<void> setBusClasses(String busId, List<String> classIds) =>
      _rpc('set_event_bus_classes', {'p_bus': busId, 'p_classes': classIds});

  /// «بيساعد في التوزيع»: the whole list (the admin or the leader only).
  Future<void> setBusHelpers(String eventId, List<String> servantIds) => _rpc(
      'set_event_bus_helpers', {'p_event': eventId, 'p_servants': servantIds});

  // ------------------------------------------------------------------ preps

  /// The activity's preps: a reviewer sees all, a servant only their own.
  Future<List<EventPrep>> preps(String eventId) => _guard(() async {
        final data = await Db.client
            .rpc('event_prep_list', params: {'p_event': eventId});
        return [
          for (final m in (data as List? ?? const []))
            EventPrep.fromMap(Map<String, dynamic>.from(m as Map)),
        ];
      });

  Future<String> assignPrep({
    required String eventId,
    required List<String> servantIds,
    required String title,
    String? brief,
    DateTime? due,
  }) =>
      _guard(() async {
        final id = await Db.client.rpc('assign_event_prep', params: {
          'p_event': eventId,
          'p_servants': servantIds,
          'p_title': title,
          'p_brief': brief,
          'p_due': due == null ? null : AppDateUtils.toIsoDate(due),
        });
        return id as String;
      });

  /// أمين الخدمة reminds the servant of a prep not started (once per 6 hours).
  Future<void> nudgePrep(String id) => _rpc('nudge_event_prep', {'p_id': id});

  Future<void> cancelPrep(String id) => _rpc('cancel_event_prep', {'p_id': id});

  /// Admin: sets exactly who a prep not sent yet (or sent back) is asked of.
  /// With none of the old servants left it starts again as asked.
  Future<void> setPrepServants(String id, List<String> servantIds) =>
      _rpc('set_event_prep_servants', {'p_id': id, 'p_servants': servantIds});

  /// Sends a prep (or sends it again after a comment) for review.
  Future<void> submitPrep(String id) => _rpc('submit_event_prep', {'p_id': id});

  Future<void> reviewPrep({
    required String id,
    required String status,
    String? comment,
  }) =>
      _rpc('review_event_prep',
          {'p_id': id, 'p_status': status, 'p_comment': comment});

  /// Saves already uploaded files (path `<prepId>/<name>`) on the prep.
  Future<void> addPrepPhotos(String prepId, List<String> storagePaths) =>
      _guard(() async {
        if (storagePaths.isEmpty) return;
        await Db.from(Db.tEventPrepPhotos).insert([
          for (final path in storagePaths)
            <String, dynamic>{'prep_id': prepId, 'storage_path': path},
        ]);
      });

  Future<void> removePrepPhoto(LessonPrepPhoto photo) async {
    await _guard(() async {
      await Db.from(Db.tEventPrepPhotos).delete().eq('id', photo.id);
    });
    // The row is what screens read; a file left behind is harmless.
    try {
      await PhotoService.remove(
        bucket: Db.bucketServantSubmissions,
        path: photo.storagePath,
      );
    } catch (_) {}
  }

  // ------------------------------------------------- «وسائل الإيضاح» of a prep

  /// A link on the prep: [fromManager] for أمين الخدمة / the leader, else
  /// the servant's own.
  Future<EventPrepAid> addPrepAidLink(
    String prepId, {
    required String title,
    required String url,
    required bool fromManager,
  }) =>
      _guard(() async {
        final row = await Db.from(Db.tEventPrepAids)
            .insert(<String, dynamic>{
              'prep_id': prepId,
              'from_manager': fromManager,
              'kind': 'link',
              'title': title.trim(),
              'url': url.trim(),
            })
            .select()
            .single();
        return EventPrepAid.fromMap(row);
      });

  /// A PDF or a picture, stored with the prep's files (`<prepId>/<name>`).
  Future<EventPrepAid> addPrepAidFile(
    String prepId, {
    required String title,
    required XFile file,
    required bool fromManager,
  }) async {
    final path = await _guard(() => PhotoService.upload(
          bucket: Db.bucketServantSubmissions,
          ownerId: prepId,
          file: file,
        ));
    try {
      final row = await Db.from(Db.tEventPrepAids)
          .insert(<String, dynamic>{
            'prep_id': prepId,
            'from_manager': fromManager,
            'kind': 'file',
            'title': title.trim(),
            'storage_path': path,
            'mime': path.toLowerCase().endsWith('.pdf')
                ? 'application/pdf'
                : 'image/${path.split('.').last.toLowerCase()}',
          })
          .select()
          .single();
      return EventPrepAid.fromMap(row);
    } catch (e) {
      // Do not leave a file nobody can see.
      try {
        await PhotoService.remove(
            bucket: Db.bucketServantSubmissions, path: path);
      } catch (_) {}
      throw AppFailure.from(e);
    }
  }

  Future<void> removePrepAid(EventPrepAid aid) async {
    await _guard(() async {
      await Db.from(Db.tEventPrepAids).delete().eq('id', aid.id);
    });
    if (aid.storagePath == null) return;
    try {
      await PhotoService.remove(
          bucket: Db.bucketServantSubmissions, path: aid.storagePath);
    } catch (_) {}
  }

  /// The prep's timeline, oldest first (readable by its servant and reviewers).
  Future<List<PrepEvent>> prepEvents(String prepId) => _guard(() async {
        final data = await Db.from(Db.tEventPrepEvents)
            .select('id, kind, body, author_name, created_at')
            .eq('prep_id', prepId)
            .order('created_at', ascending: true);
        return rows(data).map(PrepEvent.fromMap).toList();
      });
}
