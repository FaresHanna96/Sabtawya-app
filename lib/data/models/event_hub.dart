import 'parsers.dart';
import 'servant_activity.dart';

/// The tabs of an activity's page.
enum EventHubTab { overview, responsibilities, preps, payments }

/// How an activity stands on jobs and spiritual preps, and what is waiting
/// for the person looking. Read from `event_hub_summary(p_event)`.
class EventHubSummary {
  const EventHubSummary({
    this.jobsDone = 0,
    this.jobsTotal = 0,
    this.jobsUnassigned = 0,
    this.prepsAccepted = 0,
    this.prepsTotal = 0,
    this.prepsPending = 0,
    this.myOpenJobs = 0,
    this.myPrepsTodo = 0,
    this.myPrepsReturned = 0,
    this.leaderId,
    this.leaderName,
    this.iLead = false,
    this.myRsvp,
    this.canCheckIn = false,
    this.checkedIn = 0,
    this.booked,
    this.busesTotal = 0,
    this.busesNoLeader = 0,
    this.classesNoBus = 0,
    this.myBus,
    this.canEditBuses = false,
    this.seesBuses = false,
  });

  final int jobsDone;
  final int jobsTotal;

  /// Jobs nobody is on.
  final int jobsUnassigned;
  final int prepsAccepted;
  final int prepsTotal;

  /// Sent and waiting for the admin's review.
  final int prepsPending;

  /// For the person looking: jobs not done, preps asked of them and not sent,
  /// and preps sent back with a comment.
  final int myOpenJobs;
  final int myPrepsTodo;
  final int myPrepsReturned;

  /// The servant the admin named to lead the activity, and whether that is me.
  final String? leaderId;
  final String? leaderName;
  final bool iLead;

  /// My answer to «جاي معانا؟»: 0 جاي, 1 مش جاي, 2 لسه مش عارف; null when I
  /// have not answered.
  final int? myRsvp;

  /// I may tick children onto the bus on the trip day (admin, leader, or
  /// going). Only filled for one activity.
  final bool canCheckIn;

  /// Children ticked onto the bus.
  final int checkedIn;

  /// Children booked in every class (the seat count); null from an old server.
  final int? booked;

  /// «توزيع الأتوبيسات»: buses, buses with nobody leading, classes with booked
  /// children on no bus, and the bus I lead (its number).
  final int busesTotal;
  final int busesNoLeader;
  final int classesNoBus;
  final int? myBus;

  /// I may set the buses up: the admin, the leader or a bus helper.
  final bool canEditBuses;

  /// I have a bus to look at: I edit them, lead one, or my class rides one.
  final bool seesBuses;

  /// Every bus has a leader and every booked class is on a bus.
  bool get busesReady =>
      busesTotal > 0 && busesNoLeader == 0 && classesNoBus == 0;

  /// I take part in it: I lead it, answered «جاي», or have something in it.
  bool get involvesMe =>
      iLead || myRsvp == 0 || myOpenJobs + myPrepsTodo + myPrepsReturned > 0;

  /// A leader reviews the activity's preps (an admin does too: the caller
  /// adds that from the session).
  bool get canReview => iLead;

  bool get needsMe => myOpenJobs + myPrepsTodo + myPrepsReturned > 0;

  /// Something for the admin to do: preps to review, jobs with nobody on them.
  bool get needsAdmin => prepsPending + jobsUnassigned > 0;

  factory EventHubSummary.fromMap(Map<String, dynamic> map) => EventHubSummary(
        jobsDone: asInt(map['jobs_done']),
        jobsTotal: asInt(map['jobs_total']),
        jobsUnassigned: asInt(map['jobs_unassigned']),
        prepsAccepted: asInt(map['preps_accepted']),
        prepsTotal: asInt(map['preps_total']),
        prepsPending: asInt(map['preps_pending']),
        myOpenJobs: asInt(map['my_open_jobs']),
        myPrepsTodo: asInt(map['my_preps_todo']),
        myPrepsReturned: asInt(map['my_preps_returned']),
        leaderId: asTextOrNull(map['leader_id']),
        leaderName: asTextOrNull(map['leader_name']),
        iLead: map['i_lead'] == true,
        myRsvp: map['my_rsvp'] == null ? null : asInt(map['my_rsvp']),
        canCheckIn: map['can_check_in'] == true,
        checkedIn: asInt(map['checked_in']),
        booked: map['booked'] == null ? null : asInt(map['booked']),
        busesTotal: asInt(map['buses_total']),
        busesNoLeader: asInt(map['buses_no_leader']),
        classesNoBus: asInt(map['classes_no_bus']),
        myBus: map['my_bus'] == null ? null : asInt(map['my_bus']),
        canEditBuses: map['can_edit_buses'] == true,
        seesBuses: map['sees_buses'] == true,
      );
}

/// Where a job stands: asked, being worked on, finished.
enum ResponsibilityState {
  todo('todo'),
  doing('doing'),
  done('done');

  const ResponsibilityState(this.wire);

  /// The name the database uses.
  final String wire;

  static ResponsibilityState fromWire(String? value) => values.firstWhere(
        (s) => s.wire == value,
        orElse: () => ResponsibilityState.todo,
      );
}

/// One line of a servant's own checklist inside a job.
class ResponsibilityItem {
  const ResponsibilityItem({
    required this.id,
    required this.text,
    required this.done,
    this.position = 0,
    this.servantId,
    this.servantName,
  });

  final String id;
  final String text;
  final bool done;
  final int position;

  /// The servant this line is given to, if any.
  final String? servantId;
  final String? servantName;

  factory ResponsibilityItem.fromMap(Map<String, dynamic> map) =>
      ResponsibilityItem(
        id: asText(map['id']),
        text: asText(map['text']),
        done: map['done'] == true,
        position: asInt(map['position']),
        servantId: asTextOrNull(map['servant_id']),
        servantName: asTextOrNull(map['servant_name']),
      );
}

/// A job of an activity (buses, food, games ...): who is on it, where it
/// stands and the servant's checklist.
class EventResponsibility {
  const EventResponsibility({
    required this.id,
    required this.eventId,
    required this.title,
    required this.state,
    this.note,
    this.dueDate,
    this.selfAdded = false,
    this.assignees = const [],
    this.items = const [],
  });

  final String id;
  final String eventId;
  final String title;
  final String? note;
  final DateTime? dueDate;
  final ResponsibilityState state;

  /// The servant added it for themself (the admin did not assign it).
  final bool selfAdded;

  final List<({String id, String name})> assignees;
  final List<ResponsibilityItem> items;

  bool get isDone => state == ResponsibilityState.done;

  /// «شغال عليها»: not done, and a checklist line is ticked (or it was
  /// saved as «doing» before the state became a single «خلصت» switch).
  bool get underWay =>
      !isDone &&
      (state == ResponsibilityState.doing || items.any((i) => i.done));

  /// Nobody is on it.
  bool get unassigned => assignees.isEmpty;

  bool isMine(String userId) => assignees.any((a) => a.id == userId);

  /// The checklist: how many lines are ticked of how many.
  ({int done, int total}) get progress =>
      (done: items.where((i) => i.done).length, total: items.length);

  factory EventResponsibility.fromMap(Map<String, dynamic> map) =>
      EventResponsibility(
        id: asText(map['id']),
        eventId: asText(map['event_id']),
        title: asText(map['title']),
        note: asTextOrNull(map['note']),
        dueDate: asDateOrNull(map['due_date']),
        state: ResponsibilityState.fromWire(asTextOrNull(map['state'])),
        selfAdded: map['self_added'] == true,
        assignees: [
          for (final a in map['assignees'] as List? ?? const [])
            (
              id: asText((a as Map)['id']),
              name: asText(a['name']),
            ),
        ],
        items: [
          for (final i in map['items'] as List? ?? const [])
            ResponsibilityItem.fromMap(Map<String, dynamic>.from(i as Map)),
        ],
      );
}

/// A servant a job can be given or handed to.
typedef HubServant = ({String id, String name});

/// Where a spiritual prep of an activity stands.
enum EventPrepStatus {
  /// Asked of the servant, nothing sent yet.
  assigned,

  /// Sent, waiting for the reviewer.
  pending,

  /// Sent back with a comment.
  commented,
  accepted;

  static EventPrepStatus fromWire(String? wire) => values.firstWhere(
        (s) => s.name == wire,
        orElse: () => EventPrepStatus.assigned,
      );
}

/// A spiritual prep (the trip's word, a reflection, a saint's story, hymns)
/// asked of one or more servants for an activity: any of them sends it.
class EventPrep {
  const EventPrep({
    required this.id,
    required this.eventId,
    required this.servants,
    required this.title,
    this.brief,
    this.dueDate,
    this.status = EventPrepStatus.assigned,
    this.adminComment,
    this.photos = const [],
    this.aids = const [],
    this.submittedAt,
  });

  final String id;
  final String eventId;

  /// «وسائل الإيضاح»: what the managers attached and the servant's own.
  final List<EventPrepAid> aids;

  List<EventPrepAid> get managerAids =>
      aids.where((a) => a.fromManager).toList();
  List<EventPrepAid> get servantAids =>
      aids.where((a) => !a.fromManager).toList();

  /// Who it is asked of, by name.
  final List<HubServant> servants;

  /// Their names, «سارة، مينا».
  String get servantName => servants.map((s) => s.name).join('، ');

  bool hasServant(String? id) => id != null && servants.any((s) => s.id == id);

  /// The topic, e.g. «كلمة الرحلة».
  final String title;

  /// What أمين الخدمة asked for.
  final String? brief;
  final DateTime? dueDate;
  final EventPrepStatus status;
  final String? adminComment;
  final List<LessonPrepPhoto> photos;
  final DateTime? submittedAt;

  bool get isOpenForServant =>
      status == EventPrepStatus.assigned || status == EventPrepStatus.commented;

  EventPrep copyWith({
    List<LessonPrepPhoto>? photos,
    List<EventPrepAid>? aids,
  }) =>
      EventPrep(
        id: id,
        eventId: eventId,
        servants: servants,
        title: title,
        brief: brief,
        dueDate: dueDate,
        status: status,
        adminComment: adminComment,
        photos: photos ?? this.photos,
        aids: aids ?? this.aids,
        submittedAt: submittedAt,
      );

  factory EventPrep.fromMap(Map<String, dynamic> map) => EventPrep(
        id: asText(map['id']),
        eventId: asText(map['event_id']),
        servants: [
          for (final s in map['servants'] as List? ?? const [])
            (id: asText((s as Map)['id']), name: asText(s['name'])),
        ],
        title: asText(map['title']),
        brief: asTextOrNull(map['brief']),
        dueDate: asDateOrNull(map['due_date']),
        status: EventPrepStatus.fromWire(asTextOrNull(map['status'])),
        adminComment: asTextOrNull(map['admin_comment']),
        photos: [
          for (final f in (map['photos'] as List? ?? const []))
            LessonPrepPhoto.fromMap(Map<String, dynamic>.from(f as Map)),
        ],
        aids: [
          for (final a in (map['aids'] as List? ?? const []))
            EventPrepAid.fromMap(Map<String, dynamic>.from(a as Map)),
        ],
        submittedAt: asDateOrNull(map['submitted_at']),
      );

  /// The same prep as a lesson prep, so the existing review sheet and
  /// timeline show it. An unanswered request reads as pending; the topic
  /// stands where a lesson prep shows its class.
  LessonPrep toLessonPrep() => LessonPrep(
        id: id,
        servantId: servants.isEmpty ? '' : servants.first.id,
        servantName: servantName,
        sessionId: '',
        sessionDate:
            dueDate ?? submittedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
        status: status == EventPrepStatus.assigned ? 'pending' : status.name,
        photos: photos,
        adminComment: adminComment,
        className: title,
      );
}

/// One «وسيلة إيضاح» of an event prep: a link, or a PDF / picture stored with
/// the prep's files. [fromManager] tells what أمين الخدمة or the leader
/// attached from what the servant added.
class EventPrepAid {
  const EventPrepAid({
    required this.id,
    required this.prepId,
    required this.fromManager,
    required this.title,
    required this.isLink,
    this.url,
    this.storagePath,
    this.mime,
  });

  final String id;
  final String prepId;
  final bool fromManager;
  final String title;
  final bool isLink;
  final String? url;
  final String? storagePath;
  final String? mime;

  bool get isPdf =>
      mime == 'application/pdf' ||
      (storagePath ?? '').toLowerCase().endsWith('.pdf');

  factory EventPrepAid.fromMap(Map<String, dynamic> map) => EventPrepAid(
        id: asText(map['id']),
        prepId: asText(map['prep_id']),
        fromManager: map['from_manager'] == true,
        title: asText(map['title']),
        isLink: asTextOrNull(map['kind']) == 'link',
        url: asTextOrNull(map['url']),
        storagePath: asTextOrNull(map['storage_path']),
        mime: asTextOrNull(map['mime']),
      );
}

/// One bus of a trip: its number, its leader and the classes riding it.
class EventBus {
  const EventBus({
    required this.id,
    required this.number,
    this.leaderId,
    this.leaderName,
    this.classIds = const [],
  });

  final String id;
  final int number;
  final String? leaderId;
  final String? leaderName;
  final List<String> classIds;

  factory EventBus.fromMap(Map<String, dynamic> map) => EventBus(
        id: asText(map['id']),
        number: asInt(map['number']),
        leaderId: asTextOrNull(map['leader_id']),
        leaderName: asTextOrNull(map['leader_name']),
        classIds: [
          for (final c in (map['class_ids'] as List? ?? const [])) asText(c)
        ],
      );
}

/// A class that may ride a bus, with its booked children.
class BusClass {
  const BusClass({required this.id, required this.name, this.booked = 0});

  final String id;
  final String name;
  final int booked;

  factory BusClass.fromMap(Map<String, dynamic> map) => BusClass(
        id: asText(map['id']),
        name: asText(map['name']),
        booked: asInt(map['booked']),
      );
}

/// The buses of a trip and the classes to put on them.
class EventBusPlan {
  const EventBusPlan({
    this.buses = const [],
    this.classes = const [],
    this.helpers = const [],
  });

  final List<EventBus> buses;
  final List<BusClass> classes;

  /// «بيساعد في التوزيع»: servants who edit the buses with the admin and the
  /// leader.
  final List<HubServant> helpers;

  /// The bus a class rides, or null.
  EventBus? busOf(String classId) {
    for (final b in buses) {
      if (b.classIds.contains(classId)) return b;
    }
    return null;
  }

  /// Booked children on [bus].
  int kidsOn(EventBus bus) => classes
      .where((c) => bus.classIds.contains(c.id))
      .fold(0, (n, c) => n + c.booked);

  factory EventBusPlan.fromMap(Map<String, dynamic> map) => EventBusPlan(
        buses: [
          for (final m in (map['buses'] as List? ?? const []))
            EventBus.fromMap(Map<String, dynamic>.from(m as Map)),
        ],
        classes: [
          for (final m in (map['classes'] as List? ?? const []))
            BusClass.fromMap(Map<String, dynamic>.from(m as Map)),
        ],
        helpers: [
          for (final m in (map['helpers'] as List? ?? const []))
            (id: asText((m as Map)['id']), name: asText(m['name'])),
        ],
      );
}
