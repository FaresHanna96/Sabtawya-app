import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/reports.dart';
import 'package:sabtawya/data/repositories/follow_repository.dart';
import 'package:sabtawya/features/children/absence_followup_screen.dart';
import 'package:sabtawya/features/children/follow_servant_widgets.dart';

Child child(String id, {String? follow, String classId = 'c'}) => Child.fromMap({
      'id': id,
      'class_id': classId,
      'full_name': id,
      'follow_servant_id': follow,
    });

const servants = [
  FollowServant(classId: 'c', id: 'george', name: 'George'),
  FollowServant(classId: 'c', id: 'mark', name: 'Mark'),
];

void main() {
  test('the servant is read, kept by copies and never written', () {
    final c = child('1', follow: 'mark');
    expect(c.followServantId, 'mark');
    expect(c.copyWith(fullName: 'x').followServantId, 'mark');
    expect(c.toWriteMap().containsKey('follow_servant_id'), isFalse);
  });

  test('everyone sees the whole class, own list, others and unassigned', () {
    final chips = followChips(
      servants: servants,
      children: [
        child('1', follow: 'mark'),
        child('2', follow: 'george'),
        child('3', follow: 'george'),
        child('4'),
        // A servant who left counts as nobody.
        child('5', follow: 'gone'),
      ],
      me: 'mark',
    );
    expect([for (final c in chips) '${c.label} ${c.count}'], [
      '${AppStrings.followAll} 5',
      '${AppStrings.followMine} 1',
      'George 2',
      '${AppStrings.followNone} 2',
    ]);
    expect(chips.first.scope, isNull);
  });

  test('the weekly split is about the absentees and who was taken', () {
    final week = weekFollowChildren(
      [
        child('absent'),
        child('came'),
        // Taken this week and already called: stays on Mark's line.
        child('called', follow: 'mark'),
        child('left', follow: 'gone'),
      ],
      servants,
      {'absent'},
    );
    expect([for (final c in week) c.id], ['absent', 'called']);
  });

  test('a servant of another class does not count', () {
    expect(followerOf(child('1', follow: 'mark', classId: 'd'), servants),
        isNull);
  });

  testWidgets('the preview shows each move and confirms', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: FollowSplitPreview(moves: [
          FollowMove(
              childId: '1',
              childName: 'Kid',
              servantId: 'mark',
              servantName: 'Mark',
              byLocation: false),
        ]),
      ),
    ));
    expect(find.text('Kid'), findsOneWidget);
    expect(find.text('Mark'), findsOneWidget);
    expect(find.text(AppStrings.followNoPlace), findsOneWidget);
  });

  test('one list: every absent child is in exactly one group', () {
    ChildStreak run(String id, int n) => ChildStreak(
          childId: id,
          childName: id,
          classId: 'c',
          className: 'c',
          absentStreak: n,
          presentStreak: 0,
          lastPresentDate: DateTime(2026, 11, 7),
        );
    final groups = followSections(
      [run('one', 1), run('three', 3), run('six', 6), run('called', 4)],
      {
        'called':
            child('called').withVisits(
            phoneVisitDate: DateTime.now(),
            phoneVisitNotes: null,
            homeVisitDate: null,
            homeVisitNotes: null),
      },
    );
    // Longest absence first; whoever was contacted leaves the to-do groups.
    expect([for (final s in groups.long) s.childId], ['six', 'three']);
    expect([for (final s in groups.lastWeek) s.childId], ['one']);
    expect([for (final s in groups.done) s.childId], ['called']);
  });

  testWidgets('everything is on the card: record, move and how long', (t) async {
    final done = <String>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FollowCard(
          name: 'Kid',
          child: child('Kid'),
          streak: const ChildStreak(
              childId: 'Kid',
              childName: 'Kid',
              classId: 'c',
              className: 'c',
              absentStreak: 6,
              presentStreak: 0),
          onFollowedUp: () => done.add('record'),
          onMove: () => done.add('move'),
          onOpen: () => done.add('open'),
        ),
      ),
    ));
    expect(find.text(AppStrings.followSaturdays(6)), findsOneWidget);
    await t.tap(find.text(AppStrings.markFollowedUp));
    await t.tap(find.byTooltip(AppStrings.followPick));
    await t.tap(find.text('Kid'));
    expect(done, ['record', 'move', 'open']);
    expect(find.text(AppStrings.notFollowedUp), findsOneWidget);
  });

  testWidgets('after the follow-up the card says who did it', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FollowCard(
          name: 'Kid',
          child: child('Kid').withVisits(
              phoneVisitDate: DateTime.now(),
              phoneVisitNotes: null,
              homeVisitDate: null,
              homeVisitNotes: null),
          streak: ChildStreak(
              childId: 'Kid',
              childName: 'Kid',
              classId: 'c',
              className: 'c',
              absentStreak: 1,
              presentStreak: 0,
              lastPresentDate: DateTime(2026, 11, 21)),
          recordedBy: 'Mark',
          onFollowedUp: () {},
          onOpen: () {},
        ),
      ),
    ));
    expect(find.textContaining(AppStrings.visitBy('Mark')), findsOneWidget);
    expect(find.text(AppStrings.followAgain), findsOneWidget);
    expect(find.text(AppStrings.markFollowedUp), findsNothing);
  });
}
