import '../../core/utils/app_date_utils.dart';
import '../../data/models/child.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/servant_activity_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../children/absence_followup_screen.dart';
import '../children/missing_info.dart';
import 'more_entries.dart';

/// The badges on المزيد. Each number loads on its own: one that fails just
/// shows no badge, and none of them holds up the page. Failed sync is known
/// on the phone already, so it is added by the screen, not loaded here.
class MoreCounts {
  const MoreCounts._();

  static Future<Map<MoreCount, int>> load({
    required String? yearId,
    required bool isAdmin,
    // For «افتقاد الغايبين»: the children this person follows.
    String? userId,
    // The classes the numbers are about; null for every visible one.
    Set<String>? classIds,
  }) async {
    const children = ChildRepository();
    const servants = ServantRepository();
    const reports = ReportRepository();

    bool mine(String classId) => classIds?.contains(classId) ?? true;
    Future<List<Child>> myChildren() async => [
          for (final c in await children.all())
            if (mine(c.classId)) c,
        ];

    final out = <MoreCount, int>{};
    Future<void> put(MoreCount key, Future<int> Function() count) async {
      try {
        out[key] = await count();
      } catch (_) {
        // No badge rather than an error on a page of links.
      }
    }

    await Future.wait([
      // The same rule as the «افتقاد الغايبين» screen: absent and not
      // contacted since; only my own children when some are given to me.
      if (yearId != null)
        put(MoreCount.absence, () async {
          final (streaks, kids) = await (
            reports.streaks(yearId: yearId, minAbsent: 1, minPresent: 999),
            myChildren(),
          ).wait;
          final byId = {for (final c in kids) c.id: c};
          final own = {
            for (final c in kids)
              if (userId != null && c.followServantId == userId) c.id,
          };
          return streaks
              .where((s) =>
                  mine(s.classId) &&
                  (own.isEmpty || own.contains(s.childId)) &&
                  needsFollowUp(s, byId[s.childId]))
              .length;
        }),
      // The same list as «حضوره في تراجع» on «متابعة المخدومين».
      if (yearId != null)
        put(MoreCount.declining, () async {
          final (trends, kids) = await (
            reports.decliningChildren(yearId: yearId),
            myChildren(),
          ).wait;
          final ids = {for (final c in kids) c.id};
          return trends.where((t) => ids.contains(t.childId)).length;
        }),
      // These two ask for the same children at the same moment, which the
      // repository answers with one download.
      put(MoreCount.missingInfo, () async {
        return MissingInfo.filter(await myChildren(), null).length;
      }),
      put(MoreCount.birthdays, () async {
        final today = DateTime.now();
        final (kids, staff) =
            await (myChildren(), servants.servantsWithBirthdayToday()).wait;
        final kidsToday = kids.where(
          (c) =>
              c.birthDate != null &&
              AppDateUtils.isBirthdayOn(c.birthDate!, today),
        );
        return kidsToday.length + staff.length;
      }),
      if (yearId != null)
        put(MoreCount.openFair, () async {
          final today = DateTime.now();
          final fairs =
              await const TayioFairRepository().listFairs(yearId: yearId);
          return fairs.any((f) => f.statusOn(today) == FairStatus.open)
              ? 1
              : 0;
        }),
      if (isAdmin)
        put(MoreCount.invites, () async {
          return (await servants.pendingInvites()).length;
        }),
      if (isAdmin)
        put(
          MoreCount.pendingPreps,
          () => const ServantActivityRepository().pendingPrepsCount(),
        ),
    ]);
    return out;
  }
}
