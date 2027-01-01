import '../../data/models/attendance.dart';
import '../../data/models/child.dart';
import '../../data/models/profile.dart';
import '../../data/models/servant_activity.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/servant_activity_repository.dart';
import '../../data/services/excel_service.dart';
import '../servant_activities/servant_side.dart';

/// Loads and builds «تقرير سنوي - الخدام» for [year], for every place that
/// exports it. Only the servants of [classIds] (empty: every class) and of
/// [side] (null: both); [scope] says which on the sheet. Null when there is no
/// servant.
Future<List<int>?> buildServantYearlyReport({
  required AttendanceYear year,
  required Set<String> classIds,
  Gender? side,
  String? scope,
}) async {
  const repo = ServantActivityRepository();
  final results = await Future.wait<Object?>([
    repo.activitySummaries(from: year.startDate, to: year.endDate),
    repo.sessionDatesForYear(year.id),
    repo.activityDatesForYear(year.id),
    const ClassRepository().allAssignments(),
    servantIdsInScope(classIds: classIds, side: side),
  ]);
  final inScope = results[4] as Set<String>?;
  final summaries = [
    for (final s in results[0] as List<ServantActivitySummary>)
      if (inScope == null || inScope.contains(s.servantId)) s,
  ];
  if (summaries.isEmpty) return null;

  // Only the Saturdays already held, so the numbers are "so far".
  final now = DateTime.now();
  bool held(DateTime d) => !d.isAfter(now);
  return ExcelService.servantYearlyWorkbook(
    summaries: summaries,
    heldSaturdays: (results[1] as List<DateTime>).where(held).toList(),
    activitySaturdays: (results[2] as List<DateTime>).where(held).length,
    classOf: {
      for (final a in results[3] as List<ClassServant>)
        a.servantId: a.className,
    },
    scope: scope,
  );
}
