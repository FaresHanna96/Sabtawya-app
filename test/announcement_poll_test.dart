import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/announcement.dart';
import 'package:sabtawya/data/repositories/announcement_repository.dart';
import 'package:sabtawya/features/announcements/announcement_poll_view.dart';
import 'package:sabtawya/features/announcements/announcement_reads_sheet.dart';
import 'package:sabtawya/features/announcements/poll_editor.dart';

/// A narrow phone with large text.
Future<void> _pump(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(320, 700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.3)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(body: child),
  ));
  await t.pumpAndSettle();
}

AnnouncementPoll _poll({
  Set<int> mine = const {},
  bool multi = false,
  bool closed = false,
}) =>
    AnnouncementPoll(
      options: AppStrings.rsvpChoices,
      multi: multi,
      mine: mine,
      counts: [for (var i = 0; i < 3; i++) mine.contains(i) ? 1 : 0],
      closed: closed,
    );

void main() {
  group('PollDraft', () {
    test('needs two different choices', () {
      expect(const PollDraft(options: ['أ', '  ']).problem(),
          AppStrings.pollNeedsChoices);
      expect(const PollDraft(options: ['أ', ' أ ']).problem(),
          AppStrings.pollRepeated);
      expect(const PollDraft(options: ['أ', 'ب', '']).problem(), isNull);
    });

    test('cannot close in the past', () {
      final now = DateTime(2026, 12, 3, 12);
      expect(
        PollDraft(options: const ['أ', 'ب'], closesAt: now).problem(now: now),
        AppStrings.pollClosesInPast,
      );
    });
  });

  test('an announcement without a question sends none of its arguments', () {
    Map<String, Object> params(PollDraft? poll) =>
        AnnouncementRepository.sendParams(
          title: 't',
          body: 'b',
          audience: AnnouncementAudience.all,
          poll: poll,
        );
    expect(params(null).keys.where((k) => k.startsWith('p_poll')), isEmpty);
    expect(params(const PollDraft(options: [' أ ', '', 'ب']))['p_poll_options'],
        ['أ', 'ب']);
  });

  test('what a tap sends', () {
    expect(_poll().tapped(1), {1});
    expect(_poll(mine: {1}).tapped(1), isNull);
    expect(_poll(mine: {1}).tapped(0), {0});
    expect(_poll(mine: {1}, multi: true).tapped(0), {0, 1});
    expect(_poll(mine: {1}, multi: true).tapped(1), isNull);
    expect(_poll(closed: true).tapped(0), isNull);
  });

  test('reads the database answer', () {
    final poll = AnnouncementPoll.fromMap({
      'options': ['أ', 'ب'],
      'multi': false,
      'mine': [1],
      'counts': [3, 4],
      'closed': false,
      'closes_at': null,
    });
    expect(poll.mine, {1});
    expect(poll.counts, [3, 4]);
  });

  testWidgets('answering with one tap marks the choice', (t) async {
    Set<int>? sent;
    await _pump(
      t,
      AnnouncementPollView(
        load: () async => _poll(),
        answer: (c) async {
          sent = c;
          return _poll(mine: c);
        },
      ),
    );
    await t.tap(find.text('جاي'));
    await t.pumpAndSettle();
    expect(sent, {0});
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('a closed question takes no answer', (t) async {
    var asked = false;
    await _pump(
      t,
      AnnouncementPollView(
        load: () async => _poll(closed: true),
        answer: (c) async {
          asked = true;
          return _poll();
        },
      ),
    );
    await t.tap(find.text('مش جاي'));
    await t.pumpAndSettle();
    expect(asked, isFalse);
    expect(find.text(AppStrings.pollClosed), findsOneWidget);
  });

  testWidgets('an announcement without a question shows nothing', (t) async {
    await _pump(
      t,
      AnnouncementPollView(
        load: () async => null,
        answer: (c) async => _poll(),
      ),
    );
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('the editor reports the attendance preset', (t) async {
    PollDraft? draft;
    await _pump(
      t,
      SingleChildScrollView(child: PollEditor(onChanged: (d) => draft = d)),
    );
    await t.tap(find.text(AppStrings.pollRsvp));
    await t.pumpAndSettle();
    expect(draft!.cleaned, AppStrings.rsvpChoices);
    await t.tap(find.text(AppStrings.pollCustom));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'الجمعة');
    expect(draft!.problem(), AppStrings.pollNeedsChoices);
    await t.enterText(find.byType(TextField).at(1), 'السبت');
    expect(draft!.problem(), isNull);
  });

  testWidgets('the admin sees names per choice and who has not answered',
      (t) async {
    await _pump(
      t,
      AnnouncementReadsSheet(
        announcement: Announcement(
          id: 'a',
          title: 'رحلة',
          body: 'نص',
          audience: AnnouncementAudience.all,
          classNames: const [],
          createdAt: DateTime.now(),
          recipients: 2,
          readCount: 0,
          pollOptions: AppStrings.rsvpChoices,
        ),
        load: () async => const [],
        loadAnswers: () async => const [
          AnnouncementAnswer(userId: '1', fullName: 'مينا', choices: {0}),
          AnnouncementAnswer(userId: '2', fullName: 'مريم'),
        ],
        remind: () async => 1,
      ),
    );
    expect(find.text('${AppStrings.answersTab} (1)'), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, -600));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.notAnswered(1)), findsOneWidget);
    expect(find.text(AppStrings.remindUnanswered), findsOneWidget);
  });
}
