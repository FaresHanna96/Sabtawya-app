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
  Object? handOverError;

  @override
  Future<List<EventResponsibility>> responsibilities(String eventId) async =>
      [_job];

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
}
