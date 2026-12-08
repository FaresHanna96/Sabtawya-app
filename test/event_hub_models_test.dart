import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/repositories/event_hub_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _job({
  String state = 'doing',
  List<Map<String, dynamic>>? items,
  List<Map<String, dynamic>>? assignees,
}) =>
    {
      'id': 'j1',
      'event_id': 'e1',
      'title': 'الأكل والمياه',
      'note': 'ستين وجبة',
      'due_date': '2026-12-16',
      'state': state,
      'self_added': false,
      'assignees': assignees ??
          [
            {'id': 's1', 'name': 'مريم'},
            {'id': 's2', 'name': 'مينا'},
          ],
      'items': items ??
          [
            {'id': 'i1', 'text': 'المياه', 'done': true, 'position': 0},
            {'id': 'i2', 'text': 'الوجبات', 'done': true, 'position': 1},
            {
              'id': 'i3',
              'text': 'الأكياس',
              'done': false,
              'position': 2,
              'servant_id': 's2',
              'servant_name': 'مينا',
            },
          ],
    };

Map<String, dynamic> _prepMap({String status = 'assigned'}) => {
      'id': 'p1',
      'event_id': 'e1',
      'servants': [
        {'id': 's2', 'name': 'مينا'},
        {'id': 's1', 'name': 'سارة'},
      ],
      'title': 'كلمة الرحلة',
      'brief': 'عن المحبة',
      'due_date': '2026-12-17',
      'status': status,
      'admin_comment': 'زوّد الآية',
      'submitted_at': '2026-12-10T10:00:00Z',
      'photos': [
        {'id': 'f1', 'prep_id': 'p1', 'storage_path': 'p1/a.jpg'}
      ],
      'aids': [
        {
          'id': 'a1',
          'prep_id': 'p1',
          'from_manager': true,
          'kind': 'link',
          'title': 'فيديو',
          'url': 'https://example.com/v',
        },
        {
          'id': 'a2',
          'prep_id': 'p1',
          'from_manager': false,
          'kind': 'file',
          'title': 'المرجع',
          'storage_path': 'p1/ref.pdf',
          'mime': 'application/pdf',
        },
      ],
    };

void main() {
  group('buses', () {
    test('the plan reads its helpers', () {
      final plan = EventBusPlan.fromMap(const {
        'buses': [],
        'classes': [],
        'helpers': [
          {'id': 's1', 'name': 'مينا'}
        ],
      });
      expect(plan.helpers.single.name, 'مينا');
      expect(plan.helpers.single.id, 's1');
    });

    test('an older plan without helpers reads as none', () {
      expect(EventBusPlan.fromMap(const {}).helpers, isEmpty);
    });

    test('the summary says whether I see any bus', () {
      expect(EventHubSummary.fromMap(const {'sees_buses': true}).seesBuses,
          isTrue);
      expect(EventHubSummary.fromMap(const {}).seesBuses, isFalse);
    });
  });

  group('EventPrep', () {
    test('reads the database answer', () {
      final p = EventPrep.fromMap(_prepMap());
      expect(p.title, 'كلمة الرحلة');
      expect(p.servantName, 'مينا، سارة');
      expect(p.hasServant('s1'), isTrue);
      expect(p.hasServant('s3'), isFalse);
      expect(p.hasServant(null), isFalse);
      expect(p.status, EventPrepStatus.assigned);
      expect(p.photos.single.storagePath, 'p1/a.jpg');
      expect(p.dueDate, DateTime(2026, 12, 17));
    });

    test('reads its «وسائل الإيضاح», the managers\' apart from the servant\'s',
        () {
      final p = EventPrep.fromMap(_prepMap());
      expect(p.aids, hasLength(2));
      final link = p.aids.where((a) => a.fromManager).single;
      expect(link.isLink, isTrue);
      expect(link.url, 'https://example.com/v');
      expect(link.isPdf, isFalse);
      final file = p.aids.where((a) => !a.fromManager).single;
      expect(file.isLink, isFalse);
      expect(file.storagePath, 'p1/ref.pdf');
      expect(file.isPdf, isTrue);
      expect(
          EventPrepAid.fromMap(
              const {'kind': 'file', 'storage_path': 'x/a.PDF'}).isPdf,
          isTrue,
          reason: 'a PDF by its name when the type is missing');
    });

    test('an older answer without aids reads as none', () {
      final map = _prepMap()..remove('aids');
      expect(EventPrep.fromMap(map).aids, isEmpty);
    });

    test('copyWith keeps the rest', () {
      final p = EventPrep.fromMap(_prepMap());
      final q = p.copyWith(aids: const []);
      expect(q.aids, isEmpty);
      expect(q.photos, p.photos);
      expect(q.title, p.title);
      expect(q.servants, p.servants);
    });

    test('an unknown status never throws', () {
      expect(EventPrepStatus.fromWire('whatever'), EventPrepStatus.assigned);
    });

    test('the lesson-prep adapter: assigned looks pending, topic is the class',
        () {
      final lp = EventPrep.fromMap(_prepMap()).toLessonPrep();
      expect(lp.status, 'pending');
      expect(lp.className, 'كلمة الرحلة');
      expect(lp.servantName, 'مينا، سارة');
      expect(lp.servantId, 's2');
      expect(lp.adminComment, 'زوّد الآية');
      expect(lp.photos.length, 1);
      expect(lp.sessionId, '');
      expect(lp.sessionDate, DateTime(2026, 12, 17));
      expect(
          EventPrep.fromMap(_prepMap(status: 'accepted')).toLessonPrep().status,
          'accepted');
      expect(
          EventPrep.fromMap(_prepMap(status: 'commented'))
              .toLessonPrep()
              .status,
          'commented');
    });
  });

  group('EventResponsibility', () {
    test('reads the job, who is on it and its checklist', () {
      final j = EventResponsibility.fromMap(_job());
      expect(j.title, 'الأكل والمياه');
      expect(j.state, ResponsibilityState.doing);
      expect(j.dueDate, DateTime(2026, 12, 16));
      expect(j.assignees.map((a) => a.name), ['مريم', 'مينا']);
      expect(j.items.length, 3);
      expect(j.items[2].servantName, 'مينا');
      expect(j.items[2].servantId, 's2');
      expect(j.items[0].servantId, isNull);
      expect(j.isMine('s2'), isTrue);
      expect(j.isMine('s9'), isFalse);
    });

    test('the checklist progress counts the ticked items', () {
      final p = EventResponsibility.fromMap(_job()).progress;
      expect(p.done, 2);
      expect(p.total, 3);
    });

    test('a state it does not know is todo', () {
      final j = EventResponsibility.fromMap(_job(state: 'weird'));
      expect(j.state, ResponsibilityState.todo);
    });

    test('a job nobody is on is unassigned', () {
      final j = EventResponsibility.fromMap(_job(assignees: []));
      expect(j.unassigned, isTrue);
      expect(EventResponsibility.fromMap(_job()).unassigned, isFalse);
    });

    test('the state travels under its wire name', () {
      expect(ResponsibilityState.todo.wire, 'todo');
      expect(ResponsibilityState.doing.wire, 'doing');
      expect(ResponsibilityState.done.wire, 'done');
    });
  });

  test('the summary carries the leader and whether I am it', () {
    final s = EventHubSummary.fromMap({
      'leader_id': 'l1',
      'leader_name': 'القائد',
      'i_lead': true,
    });
    expect(s.leaderId, 'l1');
    expect(s.leaderName, 'القائد');
    expect(s.iLead, isTrue);
    expect(s.canReview, isTrue);
    expect(const EventHubSummary().canReview, isFalse);
  });

  group('EventHubRepository', () {
    late SupabaseClient client;
    final calls = <({String path, Object? body})>[];

    setUp(() {
      calls.clear();
      client = SupabaseClient(
        'https://example.supabase.co',
        'key',
        httpClient: MockClient((request) async {
          calls.add((path: request.url.path, body: request.body));
          final Object body = request.url.path.endsWith('/rpc/event_job_list')
              ? [_job()]
              : request.url.path.endsWith('/rpc/hub_servants')
                  ? [
                      {'id': 's1', 'name': 'مريم'}
                    ]
                  : request.url.path.endsWith('/rpc/event_hub_summary')
                      ? {'jobs_total': 4, 'jobs_done': 1}
                      : request.url.path.endsWith('/rpc/assign_responsibility')
                          ? 'j9'
                          : request.url.path.endsWith('/rpc/event_prep_list')
                              ? [_prepMap()]
                              : request.url.path
                                      .endsWith('/rpc/event_hub_summaries')
                                  ? {
                                      'e1': {
                                        'jobs_total': 6,
                                        'jobs_done': 3,
                                        'my_open_jobs': 2
                                      }
                                    }
                                  : request.url.path
                                          .endsWith('/rpc/assign_event_prep')
                                      ? 'p9'
                                      : request.url.path
                                              .endsWith('/event_prep_events')
                                          ? [
                                              {
                                                'id': 'v1',
                                                'kind': 'assigned',
                                                'author_name': 'أمين'
                                              }
                                            ]
                                          : <String, Object?>{};
          return http.Response.bytes(
            utf8.encode(jsonEncode(body)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
        postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      Db.testClient = client;
    });

    tearDown(() async {
      Db.testClient = null;
      await client.dispose();
    });

    test('lists the jobs of an activity', () async {
      final jobs = await const EventHubRepository().responsibilities('e1');
      expect(jobs.single.title, 'الأكل والمياه');
      expect(calls.single.path, endsWith('/rpc/event_job_list'));
      expect(jsonDecode(calls.single.body as String), {'p_event': 'e1'});
    });

    test('lists the servants a job can be handed to', () async {
      final s = await const EventHubRepository().servants();
      expect(s.single.name, 'مريم');
    });

    test('changes the state through its function', () async {
      await const EventHubRepository().setState('j1', ResponsibilityState.done);
      expect(calls.single.path, endsWith('/rpc/set_responsibility_state'));
      expect(jsonDecode(calls.single.body as String),
          {'p_id': 'j1', 'p_state': 'done'});
    });

    test('hands a job over as a helper or in full', () async {
      const repo = EventHubRepository();
      await repo.handOver('j1', 's2', asHelper: true);
      await repo.handOver('j1', 's3', asHelper: false);
      expect(jsonDecode(calls[0].body as String),
          {'p_id': 'j1', 'p_to': 's2', 'p_mode': 'helper'});
      expect(jsonDecode(calls[1].body as String),
          {'p_id': 'j1', 'p_to': 's3', 'p_mode': 'transfer'});
    });

    test('assigns a job to several servants', () async {
      await const EventHubRepository().assign(
        eventId: 'e1',
        title: 'الألعاب',
        note: null,
        due: DateTime(2026, 12, 17),
        servantIds: ['s1', 's2'],
      );
      expect(calls.single.path, endsWith('/rpc/assign_responsibility'));
      expect(jsonDecode(calls.single.body as String), {
        'p_event': 'e1',
        'p_title': 'الألعاب',
        'p_note': null,
        'p_due': '2026-12-17',
        'p_servants': ['s1', 's2'],
      });
    });

    test('sets the bus helpers through their function', () async {
      await const EventHubRepository().setBusHelpers('e1', ['s1', 's2']);
      expect(calls.single.path, endsWith('/rpc/set_event_bus_helpers'));
      expect(jsonDecode(calls.single.body as String), {
        'p_event': 'e1',
        'p_servants': ['s1', 's2'],
      });
    });

    test('names or clears the leader', () async {
      const repo = EventHubRepository();
      await repo.setLeader('e1', 's1');
      await repo.setLeader('e1', null);
      expect(jsonDecode(calls[0].body as String),
          {'p_event': 'e1', 'p_servant': 's1'});
      expect(jsonDecode(calls[1].body as String),
          {'p_event': 'e1', 'p_servant': null});
    });

    test('lists the preps of an activity', () async {
      final preps = await const EventHubRepository().preps('e1');
      expect(calls.single.path, endsWith('/rpc/event_prep_list'));
      expect(jsonDecode(calls.single.body as String), {'p_event': 'e1'});
      expect(preps.single.title, 'كلمة الرحلة');
    });

    test('gives a prep out, sends it, reviews it, cancels it', () async {
      const repo = EventHubRepository();
      final id = await repo.assignPrep(
        eventId: 'e1',
        servantIds: ['s1', 's2'],
        title: 'كلمة الرحلة',
        brief: 'عن المحبة',
        due: DateTime(2026, 12, 17),
      );
      expect(id, 'p9');
      await repo.submitPrep('p9');
      await repo.reviewPrep(id: 'p9', status: 'commented', comment: 'زوّد');
      await repo.cancelPrep('p9');
      expect(jsonDecode(calls[0].body as String), {
        'p_event': 'e1',
        'p_servants': ['s1', 's2'],
        'p_title': 'كلمة الرحلة',
        'p_brief': 'عن المحبة',
        'p_due': '2026-12-17',
      });
      expect(calls[1].path, endsWith('/rpc/submit_event_prep'));
      expect(jsonDecode(calls[2].body as String),
          {'p_id': 'p9', 'p_status': 'commented', 'p_comment': 'زوّد'});
      expect(calls[3].path, endsWith('/rpc/cancel_event_prep'));
    });

    test('reads a prep timeline, assigned step included', () async {
      final events = await const EventHubRepository().prepEvents('p1');
      expect(events.single.kind, 'assigned');
    });

    test('reads every activity numbers at once', () async {
      final all = await const EventHubRepository().summaries();
      expect(calls.single.path, endsWith('/rpc/event_hub_summaries'));
      expect(all['e1']!.jobsTotal, 6);
      expect(all['e1']!.myOpenJobs, 2);
    });

    test('reads the summary', () async {
      final s = await const EventHubRepository().summary('e1');
      expect(s.jobsTotal, 4);
      expect(s.jobsDone, 1);
    });
  });
}
