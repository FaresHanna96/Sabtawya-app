import '../../core/l10n/app_strings.dart';
import '../../core/services/offline_http_client.dart';
import '../../core/utils/app_failure.dart';
import '../models/parsers.dart';
import '../models/tayio_fair.dart';
import '../supabase/db.dart';

/// معارض الطايو. Reads go through the usual tables; every write that touches
/// a child goes through a server function that checks the balance, the open
/// معرض and who may do it. Those calls are never queued offline.
class TayioFairRepository {
  const TayioFairRepository();

  static const _spendSelect = '*, child:children(full_name), '
      'recorder:profiles(full_name), editor(full_name), fair:tayio_fairs(name)';

  String _day(DateTime d) => d.toIso8601String().split('T').first;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      if (OfflineHttpClient.isNetworkError(e)) {
        throw AppFailure(AppStrings.fairNeedsConnection, cause: e);
      }
      throw AppFailure.from(e);
    }
  }

  /// The year's معارض, or every year's without [yearId].
  Future<List<TayioFair>> listFairs({String? yearId}) async {
    try {
      var query = Db.from(Db.tTayioFairs).select();
      if (yearId != null) query = query.eq('year_id', yearId);
      final data = await query.order('starts_on', ascending: false);
      return rows(data).map(TayioFair.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// «معاه» for each child the reader sees, in [classId] or every class: the
  /// same number the child's wallet shows. Empty in a year with no معرض.
  Future<Map<String, int>> availableByChild(
          {required String yearId, String? classId}) =>
      _guard(() async {
        final data = await allRows((from, to) => Db.client
            .rpc('fair_wallets', params: {'p_year': yearId, 'p_class': classId})
            .order('child_id')
            .range(from, to));
        return {
          for (final r in data) r['child_id'].toString(): asInt(r['available']),
        };
      });

  Future<TayioFair> fair(String id) async {
    try {
      final data = await Db.from(Db.tTayioFairs).select().eq('id', id).single();
      return TayioFair.fromMap(data);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// How many children spent at each معرض (that the reader sees), of one year
  /// or of all.
  Future<Map<String, int>> cameCounts({String? yearId}) async {
    try {
      final spent = await allRows((from, to) {
        final q = Db.from(Db.tTayioSpends)
            .select('fair_id, child_id, fair:tayio_fairs!inner(year_id)');
        return (yearId == null ? q : q.eq('fair.year_id', yearId))
            .order('id')
            .range(from, to);
      });
      final byFair = <String, Set<String>>{};
      for (final r in spent) {
        byFair
            .putIfAbsent(r['fair_id'].toString(), () => {})
            .add(r['child_id'].toString());
      }
      return {for (final e in byFair.entries) e.key: e.value.length};
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<TayioFair> saveFair({
    String? id,
    required String yearId,
    required String name,
    required DateTime startsOn,
    required DateTime endsOn,
    required List<DateTime> openDays,
  }) =>
      _guard(() async {
        final values = {
          'year_id': yearId,
          'name': name.trim(),
          'starts_on': _day(startsOn),
          'ends_on': _day(endsOn),
          'open_days': [for (final d in openDays) _day(d)],
        };
        final data = id == null
            ? await Db.client
                .from(Db.tTayioFairs)
                .insert({...values, 'created_by': Db.userId})
                .select()
                .single()
            : await Db.client
                .from(Db.tTayioFairs)
                .update(values)
                .eq('id', id)
                .select()
                .single();
        return TayioFair.fromMap(data);
      });

  Future<void> closeFair(String id) => _guard(() => Db.client
      .from(Db.tTayioFairs)
      .update({'closed_at': DateTime.now().toUtc().toIso8601String()}).eq(
          'id', id));

  /// Opens [fair] again on [day], keeping the days it was held on. An early
  /// close is cleared only when that day is today.
  Future<void> reopenFair(TayioFair fair, DateTime day,
      {required DateTime today}) {
    final d = _day(day);
    return _guard(() => Db.client.from(Db.tTayioFairs).update({
          'open_days': {for (final o in fair.openDays) _day(o), d}.toList()
            ..sort(),
          if (d == _day(DateTime(today.year, today.month, today.day)))
            'closed_at': null,
        }).eq('id', fair.id));
  }

  Future<List<FairChild>> fairChildren(String fairId, {String? classId}) =>
      _guard(() async {
        final data = await Db.client.rpc('fair_children',
            params: {'p_fair': fairId, 'p_class': classId});
        return rows(data).map(FairChild.fromMap).toList();
      });

  Future<List<FairSpend>> spends(String fairId) => _guard(() async {
        final data = await allRows((from, to) => Db.client
            .from(Db.tTayioSpends)
            .select(_spendSelect)
            .eq('fair_id', fairId)
            .order('created_at', ascending: false)
            .order('id')
            .range(from, to));
        return data.map(FairSpend.fromMap).toList();
      });

  /// A child's spends this year, newest first.
  Future<List<FairSpend>> childSpends(String childId,
          {required String yearId}) =>
      _guard(() async {
        final data = await Db.client
            .from(Db.tTayioSpends)
            .select('*, child:children(full_name), '
                'recorder:profiles(full_name), editor(full_name), '
                'fair:tayio_fairs!inner(name, year_id)')
            .eq('child_id', childId)
            .eq('fair.year_id', yearId)
            .order('created_at', ascending: false);
        return rows(data).map(FairSpend.fromMap).toList();
      });

  /// Null in a year with no معرض: nothing counts yet.
  Future<Wallet?> wallet({required String yearId, required String childId}) =>
      _guard(() async {
        final data = await Db.client.rpc('child_wallet',
            params: {'p_year': yearId, 'p_child': childId});
        final list = rows(data);
        return list.isEmpty ? null : Wallet.fromMap(list.first);
      });

  /// [id] is made once per recording and sent again on a retry, so a reply
  /// that got lost never charges the child twice.
  Future<String> recordSpend(String fairId, String childId, int amount,
          {required String id}) =>
      _guard(() async {
        final saved = await Db.client.rpc('record_fair_spend', params: {
          'p_fair': fairId,
          'p_child': childId,
          'p_amount': amount,
          'p_id': id,
        });
        return saved.toString();
      });

  /// A new amount for a use, while its معرض is open. Every «معاه» is computed
  /// from the uses, so nothing else needs changing.
  Future<void> updateSpend(String spendId, int amount) => _guard(() => Db.client
      .rpc('update_fair_spend', params: {'p_spend': spendId, 'p_amount': amount}));

  Future<void> cancelSpend(String spendId) => _guard(
      () => Db.client.rpc('cancel_fair_spend', params: {'p_spend': spendId}));
}
