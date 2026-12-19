import 'parsers.dart';

/// What sort of activity it is; drives its icon, colour and wording.
enum EventKind {
  trip('trip', 'رحلة', 'الرحلة'),
  activity('activity', 'نشاط', 'النشاط'),
  conference('conference', 'مؤتمر', 'المؤتمر'),
  spiritual('spiritual', 'يوم روحي', 'اليوم الروحي');

  const EventKind(this.code, this.label, this.theLabel);
  final String code;
  final String label;

  /// With «ال»: «ضيف المؤتمر».
  final String theLabel;

  static EventKind of(String? code) => EventKind.values.firstWhere(
        (k) => k.code == code,
        orElse: () => EventKind.activity,
      );
}

/// «07:00:00» or «7:00» → «07:00»; null for nothing or nonsense.
String? normalizeTime(dynamic value) {
  final text = asTextOrNull(value);
  if (text == null) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(text.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${m.group(2)}';
}

class Event {
  const Event({
    required this.id,
    required this.title,
    required this.eventDate,
    required this.cost,
    required this.createdBy,
    required this.createdAt,
    this.description,
    this.yearId,
    this.paymentDeadline,
    this.kind = EventKind.activity,
    this.place,
    this.mapUrl,
    this.meetTime,
    this.returnTime,
    this.returnDate,
    this.capacity,
    this.busesNeeded,
  });

  final String id;
  final String title;
  final String? description;
  final DateTime eventDate;
  final double cost;
  final String? yearId;

  /// The last day to pay; null when none was set.
  final DateTime? paymentDeadline;
  final String createdBy;
  final DateTime createdAt;

  final EventKind kind;

  /// «هيحتاج أتوبيسات»: the activity has the «الأتوبيسات» screen. Null from
  /// an older server: on for a رحلة or a مؤتمر.
  final bool? busesNeeded;
  bool get needsBuses => busesNeeded ?? defaultNeedsBuses(kind);

  /// A رحلة or a مؤتمر starts with buses needed.
  static bool defaultNeedsBuses(EventKind kind) =>
      kind == EventKind.trip || kind == EventKind.conference;

  /// Where it is, and a maps link to it (both optional).
  final String? place;
  final String? mapUrl;

  /// When the servants and children meet and come back, as «HH:mm».
  final String? meetTime;
  final String? returnTime;

  /// The day it comes back when that is a later day (a conference); null
  /// when it comes back the same day.
  final DateTime? returnDate;

  /// The last day of it: [returnDate], else [eventDate].
  DateTime get endDate => returnDate ?? eventDate;

  /// It lasts more than one day.
  bool get isMultiDay => returnDate != null && returnDate!.isAfter(eventDate);

  /// Seats; null for no limit.
  final int? capacity;

  factory Event.fromMap(Map<String, dynamic> map) => Event(
        id: asText(map['id']),
        title: asText(map['title']),
        description: asTextOrNull(map['description']),
        eventDate: asDate(map['event_date']),
        cost: asDouble(map['cost']),
        yearId: asTextOrNull(map['year_id']),
        paymentDeadline: asDateOrNull(map['payment_deadline']),
        createdBy: asText(map['created_by']),
        createdAt: asDate(map['created_at']),
        kind: EventKind.of(asTextOrNull(map['kind'])),
        place: asTextOrNull(map['place']),
        mapUrl: asTextOrNull(map['map_url']),
        meetTime: normalizeTime(map['meet_time']),
        returnTime: normalizeTime(map['return_time']),
        returnDate: asDateOrNull(map['return_date']),
        capacity: map['capacity'] == null ? null : asInt(map['capacity']),
        busesNeeded:
            map['needs_buses'] is bool ? map['needs_buses'] as bool : null,
      );

  Event copyWith({
    String? title,
    String? description,
    DateTime? eventDate,
    double? cost,
    String? yearId,
    DateTime? paymentDeadline,
    EventKind? kind,
  }) =>
      Event(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        eventDate: eventDate ?? this.eventDate,
        cost: cost ?? this.cost,
        yearId: yearId ?? this.yearId,
        paymentDeadline: paymentDeadline ?? this.paymentDeadline,
        createdBy: createdBy,
        createdAt: createdAt,
        kind: kind ?? this.kind,
        place: place,
        mapUrl: mapUrl,
        meetTime: meetTime,
        returnTime: returnTime,
        returnDate: returnDate,
        capacity: capacity,
        busesNeeded: busesNeeded,
      );
}

/// One booked child on the trip-day bus list.
class TripRider {
  const TripRider({
    required this.childId,
    required this.childName,
    required this.classId,
    required this.className,
    this.classOrder = 0,
    this.checked = false,
    this.busNumber,
  });

  final String childId;
  final String childName;
  final String classId;
  final String className;
  final int classOrder;
  final bool checked;

  /// The bus the child's class rides; null when none is set.
  final int? busNumber;

  TripRider withChecked(bool on) => TripRider(
        childId: childId,
        childName: childName,
        classId: classId,
        className: className,
        classOrder: classOrder,
        checked: on,
        busNumber: busNumber,
      );

  factory TripRider.fromMap(Map<String, dynamic> map) => TripRider(
        childId: asText(map['child_id']),
        childName: asText(map['child_name']),
        classId: asText(map['class_id']),
        className: asText(map['class_name']),
        classOrder: asInt(map['class_order']),
        checked: map['checked'] == true,
        busNumber: map['bus_number'] == null ? null : asInt(map['bus_number']),
      );
}

class EventPayment {
  const EventPayment({
    required this.id,
    required this.eventId,
    required this.childId,
    required this.amount,
    required this.paidBy,
    required this.paidAt,
    this.notes,
    this.paymentMethod = 'cash',
  });

  final String id;
  final String eventId;
  final String childId;
  final double amount;
  final String paidBy;
  final DateTime paidAt;
  final String? notes;
  final String paymentMethod;

  bool get isTayo => paymentMethod == 'tayo';

  factory EventPayment.fromMap(Map<String, dynamic> map) => EventPayment(
        id: asText(map['id']),
        eventId: asText(map['event_id']),
        childId: asText(map['child_id']),
        amount: asDouble(map['amount']),
        paidBy: asText(map['paid_by']),
        paidAt: asDate(map['paid_at']).toLocal(),
        notes: asTextOrNull(map['notes']),
        paymentMethod: asTextOrNull(map['payment_method']) ?? 'cash',
      );
}

class ChildEventBalance {
  const ChildEventBalance({
    required this.eventId,
    required this.childId,
    required this.childName,
    required this.classId,
    required this.cost,
    required this.totalPaid,
    required this.remaining,
    this.reserved = false,
  });

  final String eventId;
  final String childId;
  final String childName;
  final String classId;
  final double cost;
  final double totalPaid;
  final double remaining;

  /// Booked a place without paying yet ("حجز بدون دفع").
  final bool reserved;

  /// Paid something: counts as booked, and cannot be un-reserved.
  bool get isPaid => totalPaid > 0;

  /// Booked the trip: reserved, or started paying.
  bool get isBooked => reserved || isPaid;

  factory ChildEventBalance.fromMap(Map<String, dynamic> map) =>
      ChildEventBalance(
        eventId: asText(map['event_id']),
        childId: asText(map['child_id']),
        childName: asText(map['child_name']),
        classId: asText(map['class_id']),
        cost: asDouble(map['cost']),
        totalPaid: asDouble(map['total_paid']),
        remaining: asDouble(map['remaining']),
        reserved: map['reserved'] == true,
      );
}

/// How one activity stands on money: who booked, who still owes, and what has
/// come in against what the booked children owe in all.
class EventPaymentSummary {
  const EventPaymentSummary({
    this.booked = 0,
    this.unpaid = 0,
    this.collected = 0,
    this.expected = 0,
    this.started = 0,
  });

  /// Children who reserved or paid something.
  final int booked;

  /// Booked children who still owe part of the cost.
  final int unpaid;

  /// Of [unpaid], those who already paid part of it («بدأ الدفع»).
  final int started;

  /// Paid the whole cost («مسدّد»).
  int get paidInFull => booked - unpaid;

  /// Paid anything at all: in full or started.
  int get paidSomething => paidInFull + started;

  /// Booked and paid nothing yet («لسه ما دفعوش»).
  int get notPaid => unpaid - started;
  final double collected;
  final double expected;

  /// Somebody booked and everybody who did has paid in full.
  bool get allPaid => booked > 0 && unpaid == 0;

  /// The summary of one activity from its children's balance lines.
  factory EventPaymentSummary.of(Iterable<ChildEventBalance> lines) {
    var booked = 0, unpaid = 0, started = 0;
    var collected = 0.0, expected = 0.0;
    for (final b in lines) {
      if (!b.isBooked) continue;
      booked++;
      collected += b.totalPaid;
      expected += b.cost;
      if (b.remaining > 0) {
        unpaid++;
        if (b.totalPaid > 0) started++;
      }
    }
    return EventPaymentSummary(
      booked: booked,
      unpaid: unpaid,
      collected: collected,
      expected: expected,
      started: started,
    );
  }
}

/// A servant and whether he is coming to an event (null = not answered).
class RsvpPerson {
  const RsvpPerson({
    required this.fullName,
    this.choice,
    this.className,
    this.classOrder,
  });

  final String fullName;
  final int? choice;

  /// The class they serve, and its place among the classes; null for one
  /// with no class (أمين الخدمة, a خادم عام) or when the list doesn't say.
  final String? className;
  final int? classOrder;

  factory RsvpPerson.fromMap(Map<String, dynamic> map) => RsvpPerson(
        fullName: asText(map['full_name']),
        choice: map['choice'] == null ? null : asInt(map['choice']),
        className: asTextOrNull(map['class_name']),
        classOrder:
            map['class_order'] == null ? null : asInt(map['class_order']),
      );
}

/// [people] by class (in the classes' order, those with no class last), the
/// order they came in kept within a class.
List<RsvpPerson> byClass(List<RsvpPerson> people) {
  final indexed = [for (var i = 0; i < people.length; i++) (i, people[i])];
  indexed.sort((a, b) {
    final x = a.$2, y = b.$2;
    if ((x.classOrder == null) != (y.classOrder == null)) {
      return x.classOrder == null ? 1 : -1;
    }
    final byOrder = (x.classOrder ?? 0).compareTo(y.classOrder ?? 0);
    if (byOrder != 0) return byOrder;
    final byName = (x.className ?? '').compareTo(y.className ?? '');
    return byName != 0 ? byName : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// An event's «جاي معانا؟» as one person sees it.
class EventRsvp {
  const EventRsvp({
    required this.counts,
    this.mine,
    this.closed = false,
    this.classmates = const <RsvpPerson>[],
    this.askedAt,
  });

  /// When I last asked the others («اسأل الخدام»); null when I never did.
  final DateTime? askedAt;

  /// Positions in `AppStrings.rsvpChoices`.
  final int? mine;
  final List<int> counts;

  /// The event's day has passed.
  final bool closed;

  /// The other servants of my class.
  final List<RsvpPerson> classmates;

  factory EventRsvp.fromMap(Map<String, dynamic> map) {
    final counts = map['counts'] as List? ?? const [];
    return EventRsvp(
      mine: map['mine'] == null ? null : asInt(map['mine']),
      counts: [
        for (var i = 0; i < 3; i++) i < counts.length ? asInt(counts[i]) : 0,
      ],
      closed: map['closed'] == true,
      classmates: [
        for (final p in map['class'] as List? ?? const [])
          RsvpPerson.fromMap(Map<String, dynamic>.from(p as Map)),
      ],
      askedAt: asDateOrNull(map['asked_at'])?.toLocal(),
    );
  }
}
