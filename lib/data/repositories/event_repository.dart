import '../../core/utils/app_failure.dart';
import '../../core/utils/arabic_sort.dart';
import '../models/event.dart';
import '../supabase/db.dart';

class EventRepository {
  const EventRepository();

  Future<EventRsvp?> rsvp(String eventId) async {
    try {
      final data =
          await Db.client.rpc('event_rsvp', params: {'p_event': eventId});
      return data is Map
          ? EventRsvp.fromMap(Map<String, dynamic>.from(data))
          : null;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<EventRsvp> setRsvp(String eventId, int choice) async {
    try {
      final data = await Db.client.rpc('set_event_rsvp',
          params: {'p_event': eventId, 'p_choice': choice});
      return EventRsvp.fromMap(Map<String, dynamic>.from(data as Map));
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Askers: every servant and their answer.
  Future<List<RsvpPerson>> rsvpList(String eventId) async {
    try {
      final data =
          await Db.client.rpc('event_rsvp_list', params: {'p_event': eventId});
      return rows(data).map(RsvpPerson.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Askers: notifies those who have not answered; returns how many.
  Future<int> askRsvp(String eventId) async {
    try {
      final data =
          await Db.client.rpc('ask_event_rsvp', params: {'p_event': eventId});
      return (data as num?)?.toInt() ?? 0;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<Event>> listEvents() async {
    try {
      final data = await Db.from(Db.tEvents)
          .select()
          .order('event_date', ascending: false);
      return rows(data).map(Event.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// One activity as it is now (after an edit, say).
  Future<Event> getEvent(String id) async {
    try {
      final data = await Db.from(Db.tEvents).select().eq('id', id).single();
      return Event.fromMap(data);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Events from today on, the nearest first: what a child can still be
  /// booked for.
  Future<List<Event>> upcomingEvents({DateTime? today}) async {
    try {
      final day = (today ?? DateTime.now()).toIso8601String().split('T').first;
      final data = await Db.from(Db.tEvents)
          .select()
          .gte('event_date', day)
          .order('event_date', ascending: true);
      return rows(data).map(Event.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<Event> createEvent({
    required String title,
    required DateTime eventDate,
    required double cost,
    String? description,
    String? yearId,
    DateTime? paymentDeadline,
    EventKind kind = EventKind.activity,
    String? place,
    String? mapUrl,
    String? meetTime,
    String? returnTime,
    DateTime? returnDate,
    int? capacity,
    bool? needsBuses,
  }) async {
    try {
      final userId = Db.userId;
      if (userId == null) throw AppFailure('ما قدرناش نتأكد من هويتك');
      final data = await Db.from(Db.tEvents)
          .insert({
            'title': title.trim(),
            'event_date': eventDate.toIso8601String().split('T').first,
            'cost': cost,
            if (description != null && description.trim().isNotEmpty)
              'description': description.trim(),
            if (yearId != null) 'year_id': yearId,
            if (paymentDeadline != null)
              'payment_deadline':
                  paymentDeadline.toIso8601String().split('T').first,
            'created_by': userId,
            'kind': kind.code,
            if (_clean(place) != null) 'place': _clean(place),
            if (_clean(mapUrl) != null) 'map_url': _clean(mapUrl),
            if (meetTime != null) 'meet_time': meetTime,
            if (returnTime != null) 'return_time': returnTime,
            if (returnDate != null)
              'return_date': returnDate.toIso8601String().split('T').first,
            if (capacity != null) 'capacity': capacity,
            if (needsBuses != null) 'needs_buses': needsBuses,
          })
          .select()
          .single();
      return Event.fromMap(data);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> updateEvent(
    String id, {
    String? title,
    DateTime? eventDate,
    double? cost,
    String? description,
    DateTime? paymentDeadline,
    bool clearPaymentDeadline = false,
    EventDetails? details,
  }) async {
    try {
      final patch = <String, dynamic>{
        if (title != null) 'title': title.trim(),
        if (eventDate != null)
          'event_date': eventDate.toIso8601String().split('T').first,
        if (cost != null) 'cost': cost,
        if (paymentDeadline != null)
          'payment_deadline':
              paymentDeadline.toIso8601String().split('T').first,
        if (clearPaymentDeadline) 'payment_deadline': null,
        if (description != null)
          'description': description.trim().isEmpty ? null : description.trim(),
        if (details != null) ...{
          'kind': details.kind.code,
          'place': _clean(details.place),
          'map_url': _clean(details.mapUrl),
          'meet_time': details.meetTime,
          'return_time': details.returnTime,
          'return_date': details.returnDate?.toIso8601String().split('T').first,
          'capacity': details.capacity,
          if (details.needsBuses != null) 'needs_buses': details.needsBuses,
        },
      };
      await Db.from(Db.tEvents).update(patch).eq('id', id);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  static String? _clean(String? v) =>
      v == null || v.trim().isEmpty ? null : v.trim();

  /// The bus list of the trip day: booked children and who got on. Empty for
  /// someone who may not tick it.
  Future<List<TripRider>> checkins(String eventId) async {
    try {
      final data = await Db.client
          .rpc('event_checkin_list', params: {'p_event': eventId});
      return [
        for (final m in (data as List? ?? const []))
          TripRider.fromMap(Map<String, dynamic>.from(m as Map)),
      ];
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Ticks (or unticks) [childIds] as on the bus, in one call: all of them
  /// or, if the server refuses one, none.
  Future<void> setCheckins(
      String eventId, List<String> childIds, bool on) async {
    try {
      await Db.client.rpc('set_event_checkins', params: {
        'p_event': eventId,
        'p_children': childIds,
        'p_on': on,
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> deleteEvent(String id) async {
    try {
      await Db.from(Db.tEvents).delete().eq('id', id);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Balances for all (active) children in this event.
  /// RLS restricts a regular servant to only their assigned class children.
  Future<List<ChildEventBalance>> balances(String eventId) async {
    try {
      final data = await Db.from(Db.vChildEventBalances)
          .select()
          .eq('event_id', eventId)
          .order('child_name');
      // Arabic alphabetical order, not the database's collation order.
      return rows(data).map(ChildEventBalance.fromMap).toList()
        ..sort((a, b) => ArabicSort.compare(a.childName, b.childName));
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// What has been collected per child for an event, split by how it was paid
  /// (`cash` / `tayo`): childId -> {method: amount}. RLS limits a servant to
  /// their own classes' payments.
  Future<Map<String, Map<String, double>>> methodTotalsByChild(
    String eventId,
  ) async {
    try {
      final data = await allRows((from, to) => Db.from(Db.tEventPayments)
          .select('child_id, amount, payment_method')
          .eq('event_id', eventId)
          .order('id')
          .range(from, to));
      final byChild = <String, Map<String, double>>{};
      for (final r in data) {
        final id = '${r['child_id']}';
        final method = (r['payment_method'] as String?) ?? 'cash';
        final amount = double.tryParse('${r['amount']}') ?? 0;
        final m = byChild[id] ??= <String, double>{'cash': 0, 'tayo': 0};
        m[method] = (m[method] ?? 0) + amount;
      }
      return byChild;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Payment history for one child in one event, newest first.
  Future<List<EventPayment>> payments(String eventId, String childId) async {
    try {
      final data = await Db.from(Db.tEventPayments)
          .select()
          .eq('event_id', eventId)
          .eq('child_id', childId)
          .order('paid_at', ascending: false);
      return rows(data).map(EventPayment.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> addPayment(
    String eventId,
    String childId,
    double amount, {
    String? notes,
    String paymentMethod = 'cash',
  }) async {
    try {
      final userId = Db.userId;
      if (userId == null) throw AppFailure('ما قدرناش نتأكد من هويتك');
      await Db.from(Db.tEventPayments).insert({
        'event_id': eventId,
        'child_id': childId,
        'amount': amount,
        'paid_by': userId,
        'paid_at': DateTime.now().toUtc().toIso8601String(),
        'payment_method': paymentMethod,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Books a place for the child without a payment.
  Future<void> reserve(String eventId, String childId) async {
    try {
      await Db.from(Db.tEventReservations).insert({
        'event_id': eventId,
        'child_id': childId,
        'reserved_by': Db.userId,
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Removes the booking (payments, if any, are kept).
  Future<void> unreserve(String eventId, String childId) async {
    try {
      final deleted = await Db.from(Db.tEventReservations)
          .delete()
          .eq('event_id', eventId)
          .eq('child_id', childId)
          .select('child_id');
      if (rows(deleted).isEmpty) {
        throw AppFailure('ما ينفعش تلغي الحجز ده (سجّله خادم تاني)');
      }
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> deletePayment(String paymentId) async {
    try {
      await Db.from(Db.tEventPayments).delete().eq('id', paymentId);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// One child's line in every event (booked or not), for ملف المخدوم.
  /// RLS limits a servant to their own classes' children.
  Future<List<ChildEventBalance>> childBalances(String childId) async {
    try {
      final data = await Db.from(Db.vChildEventBalances)
          .select()
          .eq('child_id', childId);
      return rows(data).map(ChildEventBalance.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Money summary per activity (event id -> summary), from the same balance
  /// lines the activity page uses. RLS limits a servant to their own classes.
  Future<Map<String, EventPaymentSummary>> paymentSummaries() async {
    try {
      final byEvent = <String, List<ChildEventBalance>>{};
      // The API returns at most 1000 rows a call: read page after page.
      const page = 1000;
      for (var from = 0;; from += page) {
        final data = await Db.from(Db.vChildEventBalances)
            .select()
            .order('event_id')
            .order('child_id')
            .range(from, from + page - 1);
        final list = rows(data).map(ChildEventBalance.fromMap).toList();
        for (final b in list) {
          (byEvent[b.eventId] ??= []).add(b);
        }
        if (list.length < page) break;
      }
      return {
        for (final e in byEvent.entries) e.key: EventPaymentSummary.of(e.value),
      };
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}

/// The trip facts of an activity as the form saves them; every field is
/// written (a blank one clears it).
class EventDetails {
  const EventDetails({
    this.kind = EventKind.activity,
    this.place,
    this.mapUrl,
    this.meetTime,
    this.returnTime,
    this.returnDate,
    this.capacity,
    this.needsBuses,
  });

  /// «هيحتاج أتوبيسات»; null leaves it as the server decides.
  final bool? needsBuses;
  final EventKind kind;
  final String? place;
  final String? mapUrl;
  final String? meetTime;
  final String? returnTime;

  /// Null when it comes back the same day.
  final DateTime? returnDate;
  final int? capacity;
}
