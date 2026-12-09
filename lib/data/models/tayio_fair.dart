import '../../core/utils/app_date_utils.dart';
import 'parsers.dart';

/// Where a معرض stands on a given day.
enum FairStatus { upcoming, open, finished }

/// A «معرض الطايو»: a range of days in one year where children spend طايو.
class TayioFair {
  const TayioFair({
    required this.id,
    required this.yearId,
    required this.name,
    required this.startsOn,
    required this.endsOn,
    this.closedAt,
    this.createdBy,
  });

  final String id;
  final String yearId;
  final String name;
  final DateTime startsOn;
  final DateTime endsOn;

  /// Closed early by a manager; null while it runs (or after reopening).
  final DateTime? closedAt;

  /// Who created it; they and the admin may edit, close and reopen it.
  final String? createdBy;

  factory TayioFair.fromMap(Map<String, dynamic> map) => TayioFair(
        id: asText(map['id']),
        yearId: asText(map['year_id']),
        name: asText(map['name']),
        startsOn: asDate(map['starts_on']),
        endsOn: asDate(map['ends_on']),
        closedAt: asDateOrNull(map['closed_at']),
        createdBy: asTextOrNull(map['created_by']),
      );

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  FairStatus statusOn(DateTime today) {
    final d = _day(today);
    if (closedAt != null || d.isAfter(_day(endsOn))) return FairStatus.finished;
    if (d.isBefore(_day(startsOn))) return FairStatus.upcoming;
    return FairStatus.open;
  }

  /// Whole days from [today] to the last day.
  int daysLeft(DateTime today) => AppDateUtils.daysBetween(today, endsOn);

  /// Whole days from [today] to the first day.
  int daysToStart(DateTime today) =>
      AppDateUtils.daysBetween(today, startsOn);
}

/// Open first, then upcoming, then finished; newest start first in each.
List<TayioFair> sortFairs(List<TayioFair> fairs, DateTime today) {
  int rank(TayioFair f) => switch (f.statusOn(today)) {
        FairStatus.open => 0,
        FairStatus.upcoming => 1,
        FairStatus.finished => 2,
      };
  return [...fairs]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : b.startsOn.compareTo(a.startsOn);
    });
}

/// A child's row on a معرض's page.
class FairChild {
  const FairChild({
    required this.childId,
    required this.childName,
    required this.classId,
    required this.className,
    required this.rangeEarned,
    required this.available,
    required this.spentHere,
    required this.came,
    this.markedBy,
  });

  final String childId;
  final String childName;
  final String classId;
  final String className;

  /// طايو earned in the معرض's range; null for an earlier year's معرض.
  final int? rangeEarned;

  /// What they can spend now («معاه»), never below 0.
  final int available;
  final int spentHere;
  final bool came;

  /// Who marked «حضر بس»; null when nobody did.
  final String? markedBy;

  factory FairChild.fromMap(Map<String, dynamic> map) => FairChild(
        childId: asText(map['child_id']),
        childName: asText(map['child_name']),
        classId: asText(map['class_id']),
        className: asText(map['class_name']),
        rangeEarned:
            map['range_earned'] == null ? null : asInt(map['range_earned']),
        available: asInt(map['available']),
        spentHere: asInt(map['spent_here']),
        came: asBool(map['came']),
        markedBy: asTextOrNull(map['marked_by']),
      );
}

/// One recorded spend.
class FairSpend {
  const FairSpend({
    required this.id,
    required this.fairId,
    required this.childId,
    required this.classId,
    required this.amount,
    required this.recordedBy,
    required this.createdAt,
    this.childName = '',
    this.recorderName = '',
    this.fairName = '',
  });

  final String id;
  final String fairId;
  final String childId;
  final String classId;
  final int amount;
  final String recordedBy;
  final DateTime createdAt;
  final String childName;
  final String recorderName;
  final String fairName;

  factory FairSpend.fromMap(Map<String, dynamic> map) => FairSpend(
        id: asText(map['id']),
        fairId: asText(map['fair_id']),
        childId: asText(map['child_id']),
        classId: asText(map['class_id']),
        amount: asInt(map['amount']),
        recordedBy: asText(map['recorded_by']),
        createdAt: asDate(map['created_at']).toLocal(),
        childName: _nested(map['child'], 'full_name'),
        recorderName: _nested(map['recorder'], 'full_name'),
        fairName: _nested(map['fair'], 'name'),
      );

  static String _nested(dynamic value, String key) =>
      value is Map ? asText(value[key]) : '';
}

/// A child's طايو this year: earned, spent, and what they can spend now.
class Wallet {
  const Wallet({
    required this.earned,
    required this.spent,
    required this.available,
  });

  final int earned;
  final int spent;
  final int available;

  static const empty = Wallet(earned: 0, spent: 0, available: 0);

  factory Wallet.fromMap(Map<String, dynamic> map) => Wallet(
        earned: asInt(map['earned']),
        spent: asInt(map['spent']),
        available: asInt(map['available']),
      );
}
