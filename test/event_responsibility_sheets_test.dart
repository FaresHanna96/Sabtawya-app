import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/repositories/event_hub_repository.dart';
import 'package:sabtawya/features/events/event_responsibilities_tab.dart';

final _event = Event(
  id: 'e1',
  title: 'رحلة',
  eventDate: DateTime(2026, 12, 18),
  cost: 10,
  createdBy: 'a',
  createdAt: DateTime(2026, 12, 1),
);

const _mine = (id: 'me', name: 'مريم');

final _job = EventResponsibility(
  id: 'j1',
  eventId: 'e1',
  title: 'الأكل والمياه',
  state: ResponsibilityState.todo,
  assignees: const [_mine],
);

class _Repo extends EventHubRepository {
  final assigned = <Map<String, Object?>>[];
  final own = <String>[];
  final handed = <(String, String, bool)>[];
  final setWho = <(String, List<String>)>[];
  final itemGiven = <(String, String?)>[];
  Object? handOverError;

  /// The checklist the job is shown with.
  List<ResponsibilityItem> items = const [];

  @override
  Future<List<EventResponsibility>> responsibilities(String eventId) async => [
        EventResponsibility(
          id: _job.id,
          eventId: _job.eventId,
          title: _job.title,
          state: _job.state,
          assignees: _job.assignees,
          items: items,
        ),
      ];

  @override
  Future<void> setItemServant(String itemId, String? servantId) async =>
      itemGiven.add((itemId, servantId));

  @override
  Future<List<HubServant>> servants() async => const [
        (id: 'me', name: 'مريم'),
        (id: 's2', name: 'مينا'),
        (id: 's3', name: 'ماري'),
      ];

  @override
  Future<String> assign({
    required String eventId,
    required String title,
    required String? note,
    required DateTime? due,
    required List<String> servantIds,
  }) async {
    assigned.add({'title': title, 'servants': servantIds, 'due': due});
    return 'new';
  }

  @override
  Future<String> addOwn({
    required String eventId,
    required String title,
    DateTime? due,
  }) async {
    own.add(title);
    return 'own';
  }

  final kinds = <(String, bool)>[];

  @override
  Future<void> setJobKind(String id, {required bool bus}) async =>
      kinds.add((id, bus));

  @override
  Future<void> setAssignees(String id, List<String> servantIds) async =>
      setWho.add((id, servantIds));

  @override
  Future<void> handOver(String id, String toServantId,
      {required bool asHelper}) async {
    if (handOverError != null) throw handOverError!;
    handed.add((id, toServantId, asHelper));
  }
}

Future<void> _pump(WidgetTester t, _Repo repo, {required bool admin}) async {
  t.view.physicalSize = const Size(360, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) =>
        Directionality(textDirection: TextDirection.rtl, child: app!),
    home: Scaffold(
      body: EventResponsibilitiesTab(
        event: _event,
        repo: repo,
        myId: 'me',
        isAdmin: admin,
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  group('a checklist line given to a servant', () {
    testWidgets('a servant of the job gives a line to anyone', (t) async {
      final repo = _Repo()
        ..items = const [
          ResponsibilityItem(id: 'i1', text: 'دفع العربون', done: false),
        ];
      await _pump(t, repo, admin: false);
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('item-give-i1')));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.jobItemGiveHint), findsOneWidget);
      await t.tap(find.widgetWithText(FilterChip, 'ماري'));
      await t.pump();
      await t.tap(find.byKey(const Key('servant-picker-save')));
      await t.pumpAndSettle();
      expect(repo.itemGiven, [('i1', 's3')]);
    });

    testWidgets('shows who has a line, and takes it back', (t) async {
      final repo = _Repo()
        ..items = const [
          ResponsibilityItem(
              id: 'i1',
              text: 'دفع العربون',
              done: false,
              servantId: 's2',
              servantName: 'مينا'),
        ];
      await _pump(t, repo, admin: false);
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('item-servant-i1')), findsOneWidget);
      await t.tap(find.byKey(const Key('item-give-i1')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('item-take-back')));
      await t.pumpAndSettle();
      expect(repo.itemGiven, [('i1', null)]);
    });
  });

  group('the admin gives a job out', () {
    testWidgets('save waits for a title and a servant, then assigns',
        (t) async {
      final repo = _Repo();
      await _pump(t, repo, admin: true);
      await t.tap(find.text(AppStrings.jobsAdd));
      await t.pumpAndSettle();

      FilledButton save() =>
          t.widget<FilledButton>(find.widgetWithText(FilledButton, AppStrings.jobAssignSave));
      expect(save().onPressed, isNull);

      // A template fills the title: games are a normal job.
      await t.tap(find.text(AppStrings.jobTemplates.last));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.jobTemplates.last), findsWidgets);
      expect(save().onPressed, isNull, reason: 'no servant picked yet');

      await t.tap(find.text('مينا'));
      await t.tap(find.text('ماري'));
      await t.pumpAndSettle();
      expect(save().onPressed, isNotNull);

      await t.tap(find.widgetWithText(FilledButton, AppStrings.jobAssignSave));
      await t.pumpAndSettle();
      expect(repo.assigned.single['title'], AppStrings.jobTemplates.last);
      expect(repo.assigned.single['servants'], ['s2', 's3']);
    });

    testWidgets('picking the bus type makes it «توزيع الأتوبيسات»', (t) async {
      final repo = _Repo();
      await _pump(t, repo, admin: true);
      await t.tap(find.text(AppStrings.jobsAdd));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.busesTitle));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.jobTypeBusHint), findsOneWidget);
      await t.tap(find.text('مينا'));
      await t.pumpAndSettle();
      await t.ensureVisible(
          find.widgetWithText(FilledButton, AppStrings.jobAssignSave));
      await t.tap(find.widgetWithText(FilledButton, AppStrings.jobAssignSave));
      await t.pumpAndSettle();
      expect(repo.assigned.single['title'], AppStrings.busesTitle);
      expect(repo.kinds, [('new', true)]);
    });

    testWidgets('a plain job stays plain', (t) async {
      final repo = _Repo();
      await _pump(t, repo, admin: true);
      await t.tap(find.text(AppStrings.jobsAdd));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.jobTemplates.last));
      await t.tap(find.text('مينا'));
      await t.pumpAndSettle();
      await t.ensureVisible(
          find.widgetWithText(FilledButton, AppStrings.jobAssignSave));
      await t.tap(find.widgetWithText(FilledButton, AppStrings.jobAssignSave));
      await t.pumpAndSettle();
      expect(repo.kinds, isEmpty);
    });

    testWidgets('the games job is one of the templates', (t) async {
      expect(AppStrings.jobTemplates, contains('الألعاب والمسابقات'));
    });
  });

  testWidgets('a servant adds a job for themself', (t) async {
    final repo = _Repo();
    await _pump(t, repo, admin: false);
    expect(find.text(AppStrings.jobsAdd), findsNothing);
    await t.tap(find.text(AppStrings.jobsAddOwn));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('job-title')), 'تجهيز الشنطة');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, AppStrings.jobAddOwnSave));
    await t.pumpAndSettle();
    expect(repo.own, ['تجهيز الشنطة']);
  });

  group('handing a job over', () {
    Future<void> openHandOver(WidgetTester t) async {
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.jobHandOver));
      await t.pumpAndSettle();
    }

    testWidgets('in full by default, to the servant picked', (t) async {
      final repo = _Repo();
      await _pump(t, repo, admin: false);
      await openHandOver(t);
      // Not to oneself: the picker leaves «مريم» out.
      expect(
          find.descendant(
              of: find.byType(BottomSheet), matching: find.text('مريم')),
          findsNothing);
      await t.tap(find.text('مينا'));
      await t.pump();
      await t.tap(find.text(AppStrings.jobHandOverConfirm));
      await t.pumpAndSettle();
      expect(repo.handed, [('j1', 's2', false)]);
    });

    testWidgets('as a helper when asked', (t) async {
      final repo = _Repo();
      await _pump(t, repo, admin: false);
      await openHandOver(t);
      await t.tap(find.text('ماري'));
      await t.pump();
      await t.tap(find.text(AppStrings.jobHandOverHelper));
      await t.pump();
      await t.tap(find.text(AppStrings.jobHandOverConfirm));
      await t.pumpAndSettle();
      expect(repo.handed, [('j1', 's3', true)]);
    });

    testWidgets('the server\'s refusal is shown, the sheet stays', (t) async {
      final repo = _Repo()
        ..handOverError = AppFailure('الخادم ده عليه المسؤولية دي أصلاً.');
      await _pump(t, repo, admin: false);
      await openHandOver(t);
      await t.tap(find.text('مينا'));
      await t.pump();
      await t.tap(find.text(AppStrings.jobHandOverConfirm));
      await t.pumpAndSettle();
      expect(find.text('الخادم ده عليه المسؤولية دي أصلاً.'), findsOneWidget);
      expect(repo.handed, isEmpty);
    });
  });

  group('the admin changes who is on a job', () {
    testWidgets('only the admin sees «غيّر المسؤول», not the hand-over',
        (t) async {
      await _pump(t, _Repo(), admin: true);
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.jobChangeWho), findsOneWidget);
      expect(find.text(AppStrings.jobHandOver), findsNothing);
    });

    testWidgets('a servant sees the hand-over, not «غيّر المسؤول»',
        (t) async {
      await _pump(t, _Repo(), admin: false);
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.jobChangeWho), findsNothing);
      expect(find.text(AppStrings.jobHandOver), findsOneWidget);
    });

    testWidgets('swaps the servants: current ones start picked', (t) async {
      final repo = _Repo();
      await _pump(t, repo, admin: true);
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.jobChangeWho));
      await t.pumpAndSettle();
      final save = find.byKey(const Key('servant-picker-save'));
      // Nothing changed yet: save is off.
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      await t.tap(find.widgetWithText(FilterChip, 'مريم'));
      await t.tap(find.widgetWithText(FilterChip, 'مينا'));
      await t.pump();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(repo.setWho.single.$1, 'j1');
      expect(repo.setWho.single.$2, ['s2']);
    });

    testWidgets('can leave a job with no one', (t) async {
      final repo = _Repo();
      await _pump(t, repo, admin: true);
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.jobChangeWho));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilterChip, 'مريم'));
      await t.pump();
      expect(find.text(AppStrings.jobChangeWhoNone), findsOneWidget);
      await t.tap(find.byKey(const Key('servant-picker-save')));
      await t.pumpAndSettle();
      expect(repo.setWho.single.$1, 'j1');
      expect(repo.setWho.single.$2, isEmpty);
    });
  });
}
