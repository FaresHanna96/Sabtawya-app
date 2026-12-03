import '../../core/utils/app_failure.dart';
import '../models/parsers.dart';
import '../supabase/db.dart';

/// Requests to delete an account (20261216001): the servant asks or takes it
/// back; أمين الخدمة approves with ServantRepository.deleteServant or refuses.
class AccountDeletionRepository {
  const AccountDeletionRepository();

  /// When the signed-in servant asked, or null.
  Future<DateTime?> requestedAt() async {
    try {
      final data = await Db.from(Db.tProfiles)
          .select('deletion_requested_at')
          .eq('id', Db.client.auth.currentUser!.id)
          .maybeSingle();
      return asDateOrNull(data?['deletion_requested_at']);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<DateTime?> setRequest(bool wanted) async {
    try {
      final data = await Db.client.rpc('set_account_deletion_request',
          params: {'p_wanted': wanted});
      return asDateOrNull(data);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// أمين الخدمة keeps the account and drops the request.
  Future<void> refuse(String servantId) async {
    try {
      await Db.from(Db.tProfiles).update(<String, dynamic>{
        'deletion_requested_at': null
      }).eq('id', servantId);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
