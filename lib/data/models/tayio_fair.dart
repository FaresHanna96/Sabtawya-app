import '../../core/utils/app_date_utils.dart';
import 'parsers.dart';

/// Where a معرض stands on a given day.
enum FairStatus { upcoming, open, finished }

/// A «معرض الطايو»: held on one Saturday (or opened again on others), where
/// children spend the طايو they earned in its period.
class TayioFair {
  const TayioFair({
    required this.id,
    required this.yearId,
    required this.name,
    required this.startsOn,
    required this.endsOn,
    required this.openDays,
    this.closedAt,
    this.createdBy,
  });

  final String id;
  final String yearId;
  final String name;

  /// The period whose طايو counts here; not the days it is open.
  final DateTime startsOn;
  final DateTime endsOn;

  /// The Saturdays it is held on, in order.
  final List<DateTime> openDays;

  /// When a manager closed it: no more recording that day, a later day still
  /// opens.
  final DateTime? closedAt;

  /// Who created it; they and the admin may edit, close and reopen it.
  final String? createdBy;

  factory TayioFair.fromMap(Map<String, dynamic> map) => TayioFair(
        id: asText(map['id']),
        yearId: asText(map['year_id']),
        name: asText(map['name']),
        startsOn: asDate(map['starts_on']),
        endsOn: asDate(map['ends_on']),
        openDays: [
          for (final d in (map['open_days'] as List?) ?? [map['ends_on']])
            asDate(d),
        ]..sort(),
        closedAt: asDateOrNull(map['closed_at']),
        createdBy: asTextOrNull(map['created_by']),
      );

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The day it is open on, from [today] on: today when it is open now, null
  /// when no day is left.
  DateTime? nextDay(DateTime today) {
    final d = _day(today);
    final closed = closedAt == null ? null : _day(closedAt!.toLocal());
    for (final day in openDays) {
      if (!day.isBefore(d) && (closed == null || day.isAfter(closed))) {
        return day;
      }
    }
    return null;
  }

  /// The day to show for it: the one ahead, or the last it was held on.
  DateTime dayToShow(DateTime today) => nextDay(today) ?? openDays.last;

  FairStatus statusOn(DateTime today) {
    final next = nextDay(today);
    if (next == null) return FairStatus.finished;
    return next.isAfter(_day(today)) ? FairStatus.upcoming : FairStatus.open;
  }

  /// Whole days from [today] to the day it opens.
  int daysToOpen(DateTime today) =>
      AppDateUtils.daysBetween(today, dayToShow(today));
}

/// Open first, then upcoming, then finished; newest day first in each.
List<TayioFair> sortFairs(List<TayioFair> fairs, DateTime today) {
  int rank(TayioFair f) => switch (f.statusOn(today)) {
        FairStatus.open => 0,
        FairStatus.upcoming => 1,
        FairStatus.finished => 2,
      };
  return [...fairs]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : b.dayToShow(today).compareTo(a.dayToShow(today));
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
  });

  final String childId;
  final String childName;
  final String classId;
  final String className;

  /// طايو earned in the معرض's period; null for an earlier year's معرض.
  final int? rangeEarned;

  /// What they can spend here («معاه»): the period's طايو and what was left
  /// from earlier معارض, never below 0.
  final int available;
  final int spentHere;

  /// They came when they spent here.
  bool get came => spentHere > 0;

  factory FairChild.fromMap(Map<String, dynamic> map) => FairChild(
        childId: asText(map['child_id']),
        childName: asText(map['child_name']),
        classId: asText(map['class_id']),
        className: asText(map['class_name']),
        rangeEarned:
            map['range_earned'] == null ? null : asInt(map['range_earned']),
        available: asInt(map['available']),
        spentHere: asInt(map['spent_here']),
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
    this.editedAt,
    this.editorName = '',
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

  /// When the amount was last changed; null when it never was.
  final DateTime? editedAt;
  final String editorName;

  bool get edited => editedAt != null;

  /// The same use with [amount] changed by [editor] just now.
  FairSpend editedTo(int amount, {required String editor}) => FairSpend(
        id: id,
        fairId: fairId,
        childId: childId,
        classId: classId,
        amount: amount,
        recordedBy: recordedBy,
        createdAt: createdAt,
        childName: childName,
        recorderName: recorderName,
        fairName: fairName,
        editedAt: DateTime.now(),
        editorName: editor,
      );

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
        editedAt: asDateOrNull(map['edited_at'])?.toLocal(),
        editorName: _nested(map['editor'], 'full_name'),
      );

  static String _nested(dynamic value, String key) =>
      value is Map ? asText(value[key]) : '';
}

/// A child's طايو for the معارض: earned in their periods this year, spent, and
/// what they can spend now.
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
