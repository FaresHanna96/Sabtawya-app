import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/features/servant_activities/preps_inbox_screen.dart';

LessonPrep _prep(
  String id, {
  String status = 'pending',
  required DateTime saturday,
  required DateTime sent,
  Gender? gender,
  AppRole role = AppRole.servant,
}) =>
    LessonPrep(
      id: id,
      servantId: 's-$id',
      servantName: 'خادم $id',
      sessionId: 'session',
      sessionDate: saturday,
      status: status,
      photos: const [],
      createdAt: sent,
      servantGender: gender,
      servantRole: role,
    );

void main() {
  final sat1 = DateTime(2026, 11, 7);
  final sat2 = DateTime(2026, 11, 14);

  final a = _prep('a', saturday: sat1, sent: DateTime(2026, 11, 6, 20));
  final b = _prep('b',
      status: 'accepted', saturday: sat1, sent: DateTime(2026, 11, 6, 21));
  final c = _prep('c', saturday: sat2, sent: DateTime(2026, 11, 13, 9));
  final d = _prep('d',
      status: 'commented', saturday: sat2, sent: DateTime(2026, 11, 13, 22));

  List<String> ids(Iterable<LessonPrep> l) => [for (final p in l) p.id];

  test('merge keeps each prep once, the latest sent first', () {
    // A waiting prep can also be among the recent ones.
    final all = PrepsInbox.merge([a, c], [d, c, b]);
    expect(ids(all), ['d', 'c', 'b', 'a']);
  });

  test('filters: waiting, reviewed (accepted or commented), all', () {
    final all = [a, b, c, d];
    expect(ids(PrepsInbox.filter(all, PrepsFilter.pending)), ['a', 'c']);
    expect(ids(PrepsInbox.filter(all, PrepsFilter.reviewed)), ['b', 'd']);
    expect(PrepsInbox.filter(all, PrepsFilter.all), hasLength(4));
  });

  test('grouped by Saturday, the latest Saturday first, order kept inside', () {
    final groups = PrepsInbox.bySaturday([b, a, d, c]);
    expect([for (final (day, _) in groups) day], [sat2, sat1]);
    expect(ids(groups[0].$2), ['d', 'c']);
    expect(ids(groups[1].$2), ['b', 'a']);
  });

  test('a review run goes first come, first served', () {
    expect(ids(PrepsInbox.runOrder([c, a])), ['a', 'c']);
  });

  test('a prep with no send time goes first in a run, not lost', () {
    final old = LessonPrep(
      id: 'old',
      servantId: 's',
      servantName: 'x',
      sessionId: 'y',
      sessionDate: sat1,
      status: 'pending',
      photos: const [],
    );
    expect(ids(PrepsInbox.runOrder([c, old])), ['old', 'c']);
  });

  group('خدام الولاد / خدام البنات', () {
    // As for announcements: the account's saved gender; a general servant
    // and an account with none saved are in neither group.
    final man = _prep('man',
        saturday: sat1, sent: DateTime(2026, 11, 6, 20), gender: Gender.boy);
    final woman = _prep('woman',
        saturday: sat1, sent: DateTime(2026, 11, 6, 21), gender: Gender.girl);
    final womanDone = _prep('womanDone',
        status: 'accepted',
        saturday: sat2,
        sent: DateTime(2026, 11, 13, 9),
        gender: Gender.girl);
    final unsaved =
        _prep('unsaved', saturday: sat2, sent: DateTime(2026, 11, 13, 10));
    final general = _prep('general',
        saturday: sat2,
        sent: DateTime(2026, 11, 13, 11),
        gender: Gender.boy,
        role: AppRole.generalServant);
    final admin = _prep('admin',
        saturday: sat2,
        sent: DateTime(2026, 11, 13, 12),
        gender: Gender.boy,
        role: AppRole.admin);
    final all = [man, woman, womanDone, unsaved, general, admin];

    test('everyone is listed until a group is picked', () {
      expect(PrepsInbox.byGroup(all, PrepsGroup.all), all);
    });

    test('by the account gender, an admin included', () {
      expect(ids(PrepsInbox.byGroup(all, PrepsGroup.boys)), ['man', 'admin']);
      expect(ids(PrepsInbox.byGroup(all, PrepsGroup.girls)),
          ['woman', 'womanDone']);
    });

    test('combines with the status chips', () {
      final girls = PrepsInbox.byGroup(all, PrepsGroup.girls);
      expect(ids(PrepsInbox.filter(girls, PrepsFilter.pending)), ['woman']);
      expect(
          ids(PrepsInbox.filter(girls, PrepsFilter.reviewed)), ['womanDone']);
    });

    test('the loaded row carries the gender and role of its servant', () {
      final prep = LessonPrep.fromMap({
        'id': '1',
        'profiles': {
          'full_name': 'مريم',
          'gender': 'girl',
          'role': 'general_servant',
        },
      });
      expect(prep.servantGender, Gender.girl);
      expect(prep.servantRole, AppRole.generalServant);
    });

    test('a row with no gender saved stays without one', () {
      final prep = LessonPrep.fromMap({
        'id': '1',
        'profiles': {'full_name': 'x', 'gender': null, 'role': 'servant'},
      });
      expect(prep.servantGender, isNull);
    });

    Future<void> pumpList(
      WidgetTester tester,
      List<LessonPrep> preps, {
      void Function(List<LessonPrep>)? onReviewAll,
    }) {
      var filter = PrepsFilter.pending;
      var group = PrepsGroup.all;
      return tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => PrepsInboxList(
              preps: preps,
              filter: filter,
              group: group,
              onFilter: (f) => setState(() => filter = f),
              onGroup: (g) => setState(() => group = g),
              onOpen: (_) {},
              onReviewAll: onReviewAll ?? (_) {},
            ),
          ),
        ),
      ));
    }

    testWidgets('the count, the button and the rows follow the group',
        (tester) async {
      List<LessonPrep>? run;
      await pumpList(tester, [man, woman, womanDone],
          onReviewAll: (p) => run = p);
      expect(find.text(AppStrings.prepsPendingChip(2)), findsOneWidget);
      expect(find.text(AppStrings.reviewAllInRow(2)), findsOneWidget);

      await tester.tap(find.text(AppStrings.audienceGirls));
      await tester.pump();
      expect(find.text(AppStrings.prepsPendingChip(1)), findsOneWidget);
      expect(find.text('خادم woman'), findsOneWidget);
      expect(find.text('خادم man'), findsNothing);

      await tester.tap(find.text(AppStrings.reviewAllInRow(1)));
      expect(ids(run!), ['woman']);

      // The group stays picked when the status changes.
      await tester.tap(find.text(AppStrings.all));
      await tester.pump();
      expect(find.text('خادم womanDone'), findsOneWidget);
      expect(find.text('خادم man'), findsNothing);

      await tester.tap(find.text(AppStrings.audienceAll));
      await tester.pump();
      expect(find.text('خادم man'), findsOneWidget);
    });

    testWidgets('a group with nothing waiting says so, with no button',
        (tester) async {
      await pumpList(tester, [man]);
      await tester.tap(find.text(AppStrings.audienceGirls));
      await tester.pump();
      expect(find.text(AppStrings.prepsPendingChip(0)), findsOneWidget);
      expect(find.text(AppStrings.noPendingPreps), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  testWidgets('a row shows who and which class, and no "0 files"',
      (tester) async {
    final prep = LessonPrep(
      id: 'r',
      servantId: 's',
      servantName: 'مينا فايز',
      sessionId: 'x',
      sessionDate: sat2,
      status: 'pending',
      photos: const [],
      className: '3 ولاد',
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: PrepInboxRow(prep: prep, onTap: () {})),
    ));
    expect(find.text('مينا فايز'), findsOneWidget);
    expect(find.textContaining('3 ولاد'), findsOneWidget);
    expect(find.textContaining('ملفات'), findsNothing);
    expect(find.textContaining('ملف'), findsNothing);
  });
}
