import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/announcement.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/features/announcements/announcement_answers_view.dart';
import 'package:sabtawya/features/announcements/answer_tile.dart';
import 'package:sabtawya/features/events/event_rsvp_card.dart';

/// A narrow phone with large text.
Future<void> _pump(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(320, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.4)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ));
  await t.pumpAndSettle();
}

Announcement _poll() => Announcement(
      id: 'a',
      title: 'رحلة الشتا',
      body: 'مين جاي؟',
      audience: AnnouncementAudience.people,
      classNames: const [],
      createdAt: DateTime.now(),
      recipients: 4,
      readCount: 4,
      pollOptions: AppStrings.rsvpChoices,
      answeredCount: 3,
    );

const _answers = [
  AnnouncementAnswer(userId: '1', fullName: 'مينا فادي', choices: {0}),
  AnnouncementAnswer(userId: '2', fullName: 'مريم جرجس', choices: {0}),
  AnnouncementAnswer(userId: '3', fullName: 'بيتر سمير', choices: {1}),
  AnnouncementAnswer(userId: '4', fullName: 'كيرلس عادل'),
];

Finder _chipIn(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(PersonChip));

void main() {
  group('«الردود»', () {
    testWidgets('a chip for each person, under the choice they made',
        (t) async {
      await _pump(
        t,
        AnnouncementAnswersView(
          announcement: _poll(),
          answers: _answers,
          remind: () async => 0,
        ),
      );
      for (final name in ['مينا فادي', 'مريم جرجس', 'بيتر سمير']) {
        expect(_chipIn(name), findsOneWidget, reason: name);
      }
      // Each shows its initial.
      expect(find.text('م'), findsNWidgets(2));
      // Two of three chose «جاي».
      expect(find.text('2 • 67%'), findsOneWidget);
      expect(find.text('1 • 33%'), findsOneWidget);
      // Nobody chose «لسه مش عارف».
      expect(find.text(AppStrings.nobodyChose), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('who has not answered are chips too, with the reminder',
        (t) async {
      await _pump(
        t,
        AnnouncementAnswersView(
          announcement: _poll(),
          answers: _answers,
          remind: () async => 1,
        ),
      );
      expect(find.text(AppStrings.notAnswered(1)), findsOneWidget);
      expect(_chipIn('كيرلس عادل'), findsOneWidget);
      expect(find.text(AppStrings.remindUnanswered), findsOneWidget);
    });

    testWidgets('says so when everyone answered', (t) async {
      await _pump(
        t,
        AnnouncementAnswersView(
          announcement: _poll(),
          answers: _answers.take(3).toList(),
          remind: () async => 0,
        ),
      );
      expect(find.text(AppStrings.everyoneAnswered), findsOneWidget);
      expect(find.text(AppStrings.remindUnanswered), findsNothing);
    });
  });

  testWidgets('«مين جاي؟» shows each servant as a chip in their group',
      (t) async {
    await _pump(
      t,
      const RsvpPeopleSheet(
        title: AppStrings.rsvpAllServants,
        people: [
          RsvpPerson(fullName: 'مينا فادي', choice: 0),
          RsvpPerson(fullName: 'بيتر سمير', choice: 1),
          RsvpPerson(fullName: 'كيرلس عادل'),
        ],
      ),
    );
    for (final name in ['مينا فادي', 'بيتر سمير', 'كيرلس عادل']) {
      expect(_chipIn(name), findsOneWidget, reason: name);
    }
    expect(find.text('${AppStrings.rsvpNoAnswer} (1)'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  group('«كل الخدام» by class', () {
    const people = [
      RsvpPerson(fullName: 'أمين الخدمة', choice: 0),
      RsvpPerson(
          fullName: 'مينا', choice: 0, className: '3 ولاد', classOrder: 3),
      RsvpPerson(
          fullName: 'بيتر', choice: 0, className: '1 بنات', classOrder: 1),
      RsvpPerson(
          fullName: 'كيرلس', choice: 0, className: '3 ولاد', classOrder: 3),
    ];

    test('in the classes\' order, no class last, names kept in order', () {
      expect([for (final p in byClass(people)) p.fullName],
          ['بيتر', 'مينا', 'كيرلس', 'أمين الخدمة']);
    });

    testWidgets('each answer shows its classes, in order', (t) async {
      await _pump(
        t,
        const RsvpPeopleSheet(
            title: AppStrings.rsvpAllServants, people: people),
      );
      double y(String text) => t.getTopLeft(find.text(text)).dy;
      expect(y('1 بنات') < y('3 ولاد'), isTrue);
      expect(y('3 ولاد') < y(AppStrings.rsvpNoClass), isTrue);
      expect(y('بيتر') < y('مينا'), isTrue);
      expect(t.takeException(), isNull);
    });

    testWidgets('one class only: no class names', (t) async {
      await _pump(
        t,
        const RsvpPeopleSheet(title: AppStrings.rsvpMyClass, people: [
          RsvpPerson(fullName: 'مينا', choice: 0, className: '3 ولاد'),
          RsvpPerson(fullName: 'كيرلس', className: '3 ولاد'),
        ]),
      );
      expect(find.text('3 ولاد'), findsNothing);
      expect(find.text(AppStrings.rsvpNoClass), findsNothing);
    });

    test('reads the class from the list', () {
      final p = RsvpPerson.fromMap({
        'full_name': 'مينا',
        'choice': 2,
        'class_name': '3 ولاد',
        'class_order': 3
      });
      expect(p.className, '3 ولاد');
      expect(p.classOrder, 3);
      expect(RsvpPerson.fromMap({'full_name': 'x'}).className, isNull);
    });
  });
}
