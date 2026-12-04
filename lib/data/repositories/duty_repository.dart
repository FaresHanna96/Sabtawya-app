import '../../core/utils/app_failure.dart';
import '../models/duty.dart';
import '../supabase/db.dart';

/// جدول مهام السبت (migration 20261214001).
class DutyRepository {
  const DutyRepository();

  /// The next [weeks] Saturdays, this one first.
  Future<List<DutyDay>> board({int weeks = 5}) async {
    try {
      final data =
          await Db.client.rpc('duty_board', params: {'p_weeks': weeks});
      return rows(data).map(DutyDay.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Past Saturdays, newest first.
  Future<List<DutyDay>> history() async {
    try {
      final data = await Db.client.rpc('duty_history');
      return rows(data).map(DutyDay.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<DutyRole>> roles() async {
    try {
      final data = await Db.from('duty_roles')
          .select('id, name, class_id, duty_role_members(servant_id, sort)')
          .eq('is_active', true)
          .order('sort', ascending: true)
          .order('created_at', ascending: true)
          .order('name', ascending: true);
      return rows(data).map(DutyRole.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// [id] null adds a job. [servantIds] are in turn order.
  Future<void> saveRole({
    String? id,
    required String name,
    String? classId,
    required List<String> servantIds,
  }) async {
    try {
      await Db.client.rpc('save_duty_role', params: {
        'p_id': id,
        'p_name': name,
        'p_class_id': classId,
        'p_servant_ids': servantIds,
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> deleteRole(String id) async {
    try {
      await Db.client.rpc('delete_duty_role', params: {'p_role': id});
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// The next [weeks] Saturdays; «وزّع السبوت الجاية» takes eight. Days already
  /// filled further ahead are filled again, never cut.
  Future<void> fill({int weeks = 8}) async {
    try {
      await Db.client.rpc('generate_duty_roster', params: {'p_weeks': weeks});
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> setServant(
      String roleId, DateTime date, String servantId) async {
    try {
      await Db.client.rpc('set_duty_servant', params: {
        'p_role': roleId,
        'p_date': '${date.year}-${'${date.month}'.padLeft(2, '0')}-'
            '${'${date.day}'.padLeft(2, '0')}',
        'p_servant': servantId,
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
