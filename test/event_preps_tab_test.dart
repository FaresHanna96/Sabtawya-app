import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/data/repositories/event_hub_repository.dart';
import 'package:sabtawya/features/events/event_preps_tab.dart';

final _event = Event(
  id: 'e1',
  title: 'رحلة',
  eventDate: DateTime(2026, 12, 18),
  cost: 10,
  createdBy: 'a',
  createdAt: DateTime(2026, 12, 1),
);

EventPrep _prep(String id, String title, EventPrepStatus status,
        {String servant = 'سارة',
        String servantId = 's1',
        List<HubServant>? servants,
        int photos = 0,
        List<EventPrepAid> aids = const [],
        DateTime? due}) =>
    EventPrep(
      id: id,
      eventId: 'e1',
      servants: servants ?? [(id: servantId, name: servant)],
      title: title,
      status: status,
      dueDate: due,
      photos: [
        for (var i = 0; i < photos; i++)
          LessonPrepPhoto(id: '$id-$i', prepId: id, storagePath: '$id/$i.jpg'),
      ],
      aids: aids,
    );

EventPrepAid _aid(String id, {required bool manager, String? path}) =>
    EventPrepAid(
      id: id,
      prepId: 'p1',
      fromManager: manager,
      title: 'وسيلة $id',
      isLink: path == null,
      url: path == null ? 'https://example.com/$id' : null,
      storagePath: path,
      mime: path == null
          ? null
          : (path.endsWith('.pdf') ? 'application/pdf' : 'image/png'),
    );

class _Repo extends EventHubRepository {
  _Repo(this.items);
  List<EventPrep> items;
  final reviews = <(String, String, String?)>[];
  final assigned = <Map<String, Object?>>[];
  final submitted = <String>[];
  final cancelled = <String>[];
  final moved = <(String, List<String>)>[];
  final nudged = <String>[];
  final aidsAdded = <(String, String, String, bool)>[];
  final aidsRemoved = <String>[];
  Object? nudgeError;

  @override
  Future<EventPrepAid> addPrepAidLink(String prepId,
      {required String title,
      required String url,
      required bool fromManager}) async {
    aidsAdded.add((prepId, title, url, fromManager));
    return EventPrepAid(
        id: 'a${aidsAdded.length}',
        prepId: prepId,
        fromManager: fromManager,
        title: title,
        isLink: true,
        url: url);
  }

  @override
  Future<void> removePrepAid(EventPrepAid aid) async => aidsRemoved.add(aid.id);

  @override
  Future<List<EventPrep>> preps(String eventId) async => items;

  @override
  Future<List<HubServant>> servants() async => const [
        (id: 's1', name: 'سارة'),
        (id: 's2', name: 'مينا'),
      ];

  @override
  Future<List<PrepEvent>> prepEvents(String prepId) async => const [];

  @override
  Future<void> reviewPrep(
      {required String id, required String status, String? comment}) async {
    reviews.add((id, status, comment));
  }

  @override
  Future<String> assignPrep({
    required String eventId,
    required List<String> servantIds,
    required String title,
    String? brief,
    DateTime? due,
  }) async {
    assigned.add(
        {'servants': servantIds, 'title': title, 'brief': brief, 'due': due});
    return 'new';
  }

  @override
  Future<void> submitPrep(String id) async => submitted.add(id);

  @override
  Future<void> cancelPrep(String id) async => cancelled.add(id);

  @override
  Future<void> setPrepServants(String id, List<String> servantIds) async =>
      moved.add((id, servantIds));

  @override
  Future<void> nudgePrep(String id) async {
    if (nudgeError != null) throw nudgeError!;
    nudged.add(id);
  }
}

Future<void> _pump(WidgetTester t, _Repo repo,
    {bool admin = false, String me = 's1', double scale = 1.0}) async {
  t.view.physicalSize = const Size(360, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(
      body: EventPrepsTab(
        event: _event,
        repo: repo,
        myId: me,
        isAdmin: admin,
        canReview: admin,
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a servant sees their preps and has no add button', (t) async {
    await _pump(
        t, _Repo([_prep('p1', 'كلمة الرحلة', EventPrepStatus.assigned)]));
    expect(find.text('كلمة الرحلة'), findsOneWidget);
    expect(find.text(AppStrings.prepsAdd), findsNothing);
  });

  testWidgets('the deadline shows on the row, late ones are marked', (t) async {
    await _pump(
      t,
      _Repo([
        _prep('p1', 'كلمة الرحلة', EventPrepStatus.assigned,
            due: DateTime(2020, 1, 1)),
        _prep('p2', 'تأمل', EventPrepStatus.assigned,
            due: DateTime(2099, 1, 1)),
      ]),
    );
    // Far past: «متأخر … أيام»; far ahead: no tag.
    expect(find.textContaining(AppStrings.prepOverdue), findsOneWidget);
    expect(find.textContaining(AppStrings.prepDueLabel), findsNWidgets(2));
  });

  group('the servant fulfils a prep', () {
    testWidgets('sending waits for a file', (t) async {
      final repo =
          _Repo([_prep('p1', 'كلمة الرحلة', EventPrepStatus.assigned)]);
      await _pump(t, repo);
      await t.tap(find.text('كلمة الرحلة'));
      await t.pumpAndSettle();
      final send = find.widgetWithText(FilledButton, AppStrings.prepFulfilSend);
      expect(t.widget<FilledButton>(send).onPressed, isNull);
    });

    testWidgets('a returned prep with files can be sent again', (t) async {
      final repo = _Repo([
        _prep('p1', 'كلمة الرحلة', EventPrepStatus.commented, photos: 1),
      ]);
      await _pump(t, repo);
      await t.tap(find.text('كلمة الرحلة'));
      await t.pumpAndSettle();
      final send = find.widgetWithText(FilledButton, AppStrings.prepResend);
      expect(t.widget<FilledButton>(send).onPressed, isNotNull);
      await t.tap(send);
      await t.pumpAndSettle();
      expect(repo.submitted, ['p1']);
    });
  });

  group('the admin', () {
    final items = [
      _prep('p1', 'كلمة الرحلة', EventPrepStatus.accepted, photos: 1),
      _prep('p2', 'تأمل روحي', EventPrepStatus.pending,
          photos: 1, servant: 'مينا', servantId: 's2'),
      _prep('p3', 'قصة قديس', EventPrepStatus.pending, photos: 1),
    ];

    testWidgets('sees the pending ones first and can start a review run',
        (t) async {
      await _pump(t, _Repo(items), admin: true, me: 'admin');
      expect(find.text(AppStrings.prepsStartReview(2)), findsOneWidget);
      final first = t.getTopLeft(find.text('تأمل روحي')).dy;
      final accepted = t.getTopLeft(find.text('كلمة الرحلة')).dy;
      expect(first, lessThan(accepted));
    });

    testWidgets('accepting a prep reviews it as accepted, no share switch',
        (t) async {
      final repo = _Repo(items);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('تأمل روحي'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text(AppStrings.sharePrep), findsNothing);
      await t.tap(find.text(AppStrings.acceptPrep));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(repo.reviews, [('p2', 'accepted', null)]);
    });

    testWidgets('gives a prep out: topic chip, servant, then save', (t) async {
      final repo = _Repo(items);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text(AppStrings.prepsAdd));
      await t.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, AppStrings.prepAssignSave);
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      await t.tap(find.widgetWithText(ActionChip, AppStrings.prepTopics.first));
      await t.pump();
      expect(t.widget<FilledButton>(save).onPressed, isNull,
          reason: 'no servant yet');
      await t.tap(find.widgetWithText(FilterChip, 'مينا'));
      await t.pump();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(repo.assigned.single['servants'], ['s2']);
      expect(repo.assigned.single['title'], AppStrings.prepTopics.first);
    });

    testWidgets('gives one prep to two servants, and a tap takes one off',
        (t) async {
      final repo = _Repo(items);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text(AppStrings.prepsAdd));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ActionChip, AppStrings.prepTopics.first));
      await t.tap(find.widgetWithText(FilterChip, 'سارة'));
      await t.tap(find.widgetWithText(FilterChip, 'مينا'));
      await t.pump();
      await t.tap(find.widgetWithText(FilterChip, 'سارة'));
      await t.pump();
      await t.tap(find.widgetWithText(FilterChip, 'سارة'));
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, AppStrings.prepAssignSave));
      await t.pumpAndSettle();
      expect((repo.assigned.single['servants']! as List).toSet(), {'s1', 's2'});
    });

    testWidgets('a servant on a shared prep sees who else is on it', (t) async {
      final repo = _Repo([
        _prep('p9', 'ترانيم', EventPrepStatus.assigned, servants: const [
          (id: 's1', name: 'سارة'),
          (id: 's2', name: 'مينا')
        ])
      ]);
      await _pump(t, repo, me: 's2');
      expect(find.text('سارة، مينا'), findsOneWidget);
      await t.tap(find.text('ترانيم'));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.prepFulfilSend), findsOneWidget,
          reason: 'any of its servants sends it');
    });

    testWidgets('reminds a servant who has not started, once per tap',
        (t) async {
      final repo = _Repo([
        _prep('p9', 'ترانيم', EventPrepStatus.assigned,
            servant: 'مينا', servantId: 's2')
      ]);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('ترانيم'));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.prepNudge));
      await t.pumpAndSettle();
      expect(repo.nudged, ['p9']);
    });

    testWidgets('shows the server refusal when reminded too soon', (t) async {
      final repo = _Repo([
        _prep('p9', 'ترانيم', EventPrepStatus.assigned,
            servant: 'مينا', servantId: 's2')
      ])
        ..nudgeError = AppFailure('اتبعتله تذكير من شوية، استنى شوية.');
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('ترانيم'));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.prepNudge));
      await t.pumpAndSettle();
      expect(find.text('اتبعتله تذكير من شوية، استنى شوية.'), findsOneWidget);
      expect(repo.nudged, isEmpty);
    });

    testWidgets('changes who a prep is asked of: adds a second servant',
        (t) async {
      final repo = _Repo([
        _prep('p9', 'ترانيم', EventPrepStatus.assigned,
            servant: 'مينا', servantId: 's2')
      ]);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('ترانيم'));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.prepReassign));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilterChip, 'سارة'));
      await t.pump();
      await t.tap(find.byKey(const Key('servant-picker-save')));
      await t.pumpAndSettle();
      expect(repo.moved.single.$1, 'p9');
      expect(repo.moved.single.$2.toSet(), {'s1', 's2'});
    });

    testWidgets('a prep waiting for review cannot be moved', (t) async {
      final repo = _Repo([
        _prep('p9', 'ترانيم', EventPrepStatus.pending,
            servant: 'مينا', servantId: 's2')
      ]);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('ترانيم'));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.prepReassign), findsNothing);
    });

    testWidgets('cancels a request nobody has started', (t) async {
      final repo = _Repo([
        _prep('p9', 'ترانيم', EventPrepStatus.assigned,
            servant: 'مينا', servantId: 's2')
      ]);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('ترانيم'));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.prepCancelRequest));
      await t.pumpAndSettle();
      // The confirmation dialog.
      await t.tap(find.text(AppStrings.prepCancelRequest).last);
      await t.pumpAndSettle();
      expect(repo.cancelled, ['p9']);
    });
  });

  group('«وسائل الإيضاح»', () {
    Future<void> addLink(WidgetTester t, String title, String url) async {
      await t.tap(find.text(AppStrings.prepAidAdd).last);
      await t.pumpAndSettle();
      await t.enterText(
          find.widgetWithText(TextFormField, AppStrings.materialTitle), title);
      await t.enterText(
          find.widgetWithText(TextFormField, AppStrings.materialUrl), url);
      await t.tap(find.widgetWithText(FilledButton, AppStrings.save));
      await t.pumpAndSettle();
    }

    testWidgets('the servant sees the managers\' aids and adds their own',
        (t) async {
      final repo = _Repo([
        _prep('p1', 'كلمة الرحلة', EventPrepStatus.assigned, aids: [
          _aid('m1', manager: true),
          _aid('m2', manager: true, path: 'p1/ref.pdf'),
          _aid('m3', manager: true, path: 'p1/pic.png'),
        ]),
      ]);
      await _pump(t, repo);
      expect(find.text(AppStrings.prepAidsCount(3)), findsOneWidget,
          reason: 'the row says the prep has aids');
      await t.tap(find.text('كلمة الرحلة'));
      await t.pumpAndSettle();
      final manager = find.byKey(const Key('prep-aids-manager'));
      expect(find.descendant(of: manager, matching: find.text('وسيلة m1')),
          findsOneWidget);
      // Two groups: each says whose it is.
      expect(find.text(AppStrings.prepAidsFromManager), findsOneWidget);
      expect(find.text(AppStrings.prepAidsFromServant), findsOneWidget);
      // Each kind has its icon.
      expect(
          find.descendant(
              of: manager, matching: find.byIcon(Icons.link_rounded)),
          findsOneWidget);
      expect(
          find.descendant(
              of: manager,
              matching: find.byIcon(Icons.picture_as_pdf_outlined)),
          findsOneWidget);
      expect(
          find.descendant(
              of: manager, matching: find.byIcon(Icons.image_outlined)),
          findsOneWidget);
      // The servant cannot change the managers' aids.
      expect(find.descendant(of: manager, matching: find.byIcon(Icons.close)),
          findsNothing);
      expect(
          find.descendant(
              of: manager, matching: find.text(AppStrings.prepAidAdd)),
          findsNothing);

      final own = find.byKey(const Key('prep-aids-servant'));
      expect(own, findsOneWidget);
      await addLink(t, 'فيديو', 'https://example.com/v');
      expect(repo.aidsAdded, [('p1', 'فيديو', 'https://example.com/v', false)]);
      expect(find.descendant(of: own, matching: find.text('فيديو')),
          findsOneWidget);
    });

    testWidgets('an accepted prep: the servant only reads the aids', (t) async {
      final repo = _Repo([
        _prep('p1', 'كلمة الرحلة', EventPrepStatus.accepted,
            photos: 1, aids: [_aid('s1', manager: false)]),
      ]);
      await _pump(t, repo);
      await t.tap(find.text('كلمة الرحلة'));
      await t.pumpAndSettle();
      expect(find.text('وسيلة s1'), findsOneWidget);
      expect(find.text(AppStrings.prepAidAdd), findsNothing);
      expect(find.byKey(const Key('prep-aids-manager')), findsNothing,
          reason: 'no managers\' aids and nothing to add');
      expect(find.text(AppStrings.prepAidsFromServant), findsNothing,
          reason: 'one group alone needs no «من …» label');
    });

    testWidgets('a prep with no aids and nobody to add shows no section',
        (t) async {
      final repo = _Repo([
        _prep('p1', 'كلمة الرحلة', EventPrepStatus.accepted, photos: 1),
      ]);
      await _pump(t, repo);
      await t.tap(find.text('كلمة الرحلة'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('prep-aids')), findsNothing);
    });

    testWidgets('the admin attaches and removes their own aids only',
        (t) async {
      final repo = _Repo([
        _prep('p9', 'ترانيم', EventPrepStatus.assigned,
            servant: 'مينا',
            servantId: 's2',
            aids: [_aid('s1', manager: false)]),
      ]);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('ترانيم'));
      await t.pumpAndSettle();
      final own = find.byKey(const Key('prep-aids-servant'));
      expect(find.descendant(of: own, matching: find.byIcon(Icons.close)),
          findsNothing,
          reason: 'the servant\'s aid is theirs');
      expect(
          find.descendant(of: own, matching: find.text(AppStrings.prepAidAdd)),
          findsNothing);

      await addLink(t, 'مرجع', 'https://example.com/r');
      expect(repo.aidsAdded.single.$4, isTrue, reason: 'a manager aid');
      final manager = find.byKey(const Key('prep-aids-manager'));
      await t.tap(
          find.descendant(of: manager, matching: find.byIcon(Icons.close)));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.delete).last);
      await t.pumpAndSettle();
      expect(repo.aidsRemoved, ['a1']);
      expect(find.text('مرجع'), findsNothing);
    });

    testWidgets('the reviewer sees the servant\'s aids on the review sheet',
        (t) async {
      final repo = _Repo([
        _prep('p2', 'تأمل روحي', EventPrepStatus.pending,
            photos: 1, aids: [_aid('s1', manager: false)]),
      ]);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text('تأمل روحي'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.scrollUntilVisible(find.text('وسيلة s1'), 200,
          scrollable: find.byType(Scrollable).last);
      expect(find.text('وسيلة s1'), findsOneWidget);
    });

    testWidgets('giving a prep out attaches aids once it exists', (t) async {
      final repo = _Repo(
          [_prep('p1', 'كلمة الرحلة', EventPrepStatus.accepted, photos: 1)]);
      await _pump(t, repo, admin: true, me: 'admin');
      await t.tap(find.text(AppStrings.prepsAdd));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ActionChip, AppStrings.prepTopics.first));
      await t.tap(find.widgetWithText(FilterChip, 'مينا'));
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('prep-add-aid')));
      await t.tap(find.byKey(const Key('prep-add-aid')));
      await t.pumpAndSettle();
      await t.enterText(
          find.widgetWithText(TextFormField, AppStrings.materialTitle),
          'فيديو');
      await t.enterText(
          find.widgetWithText(TextFormField, AppStrings.materialUrl),
          'https://example.com/v');
      await t.tap(find.widgetWithText(FilledButton, AppStrings.save));
      await t.pumpAndSettle();
      expect(find.text('فيديو'), findsOneWidget, reason: 'kept as a draft');
      expect(repo.aidsAdded, isEmpty, reason: 'nothing saved before the prep');
      await t.ensureVisible(
          find.widgetWithText(FilledButton, AppStrings.prepAssignSave));
      await t.tap(find.widgetWithText(FilledButton, AppStrings.prepAssignSave));
      await t.pumpAndSettle();
      expect(repo.assigned, hasLength(1));
      expect(repo.aidsAdded, [('new', 'فيديو', 'https://example.com/v', true)]);
    });
  });

  testWidgets('fits a small phone with large text', (t) async {
    await _pump(
      t,
      _Repo([
        _prep('p1', 'كلمة الرحلة الطويلة جداً عن المحبة والخدمة',
            EventPrepStatus.pending,
            due: DateTime(2020, 1, 1), photos: 1),
      ]),
      admin: true,
      me: 'admin',
      scale: 1.5,
    );
    expect(tester(t), isNull);
  });
}

Object? tester(WidgetTester t) => t.takeException();
