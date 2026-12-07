import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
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

EventResponsibility _job(
  String id,
  String title, {
  List<({String id, String name})> on = const [],
  ResponsibilityState state = ResponsibilityState.todo,
  List<ResponsibilityItem> items = const [],
  bool self = false,
}) =>
    EventResponsibility(
      id: id,
      eventId: 'e1',
      title: title,
      state: state,
      dueDate: DateTime(2026, 12, 16),
      assignees: on,
      items: items,
      selfAdded: self,
    );

const _me = (id: 'me', name: 'مريم');
const _other = (id: 'o', name: 'مينا');

class _FakeRepo extends EventHubRepository {
  _FakeRepo(this.jobs);

  List<EventResponsibility> jobs;
  final stateCalls = <(String, ResponsibilityState)>[];
  final noteCalls = <(String, String)>[];
  final itemToggles = <(String, bool)>[];
  final removed = <String>[];

  @override
  Future<List<EventResponsibility>> responsibilities(String eventId) async =>
      jobs;

  @override
  Future<void> setState(String id, ResponsibilityState state) async =>
      stateCalls.add((id, state));

  @override
  Future<void> saveNote(String id, String note) async =>
      noteCalls.add((id, note));

  @override
  Future<void> toggleItem(String itemId, bool done) async =>
      itemToggles.add((itemId, done));

  @override
  Future<void> remove(String id) async => removed.add(id);

  @override
  Future<EventBusPlan> buses(String eventId) async => const EventBusPlan();
}

Future<void> _pump(
  WidgetTester t,
  _FakeRepo repo, {
  bool admin = false,
  double scale = 1.0,
  Event? event,
  bool settle = true,
}) async {
  t.view.physicalSize = const Size(320, 760);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(
      body: EventResponsibilitiesTab(
        event: event ?? _event,
        repo: repo,
        myId: 'me',
        isAdmin: admin,
      ),
    ),
  ));
  // The empty page keeps moving, so it is pumped for a while instead.
  if (settle) {
    await t.pumpAndSettle();
  } else {
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }
}

void main() {
  final jobs = [
    _job('1', 'الأكل والمياه',
        on: [_me],
        state: ResponsibilityState.doing,
        items: const [
          ResponsibilityItem(id: 'i1', text: 'المياه', done: true),
          ResponsibilityItem(id: 'i2', text: 'الوجبات', done: false),
        ]),
    _job('2', 'الأتوبيسات', on: [_other], state: ResponsibilityState.done),
    _job('3', 'الكشوف'),
    _job('4', 'تجهيز الشنطة', on: [_me], self: true),
  ];

  testWidgets('lists the jobs: who is on them, the checklist, the flags',
      (t) async {
    await _pump(t, _FakeRepo(jobs));
    expect(find.text('الأكل والمياه'), findsOneWidget);
    expect(find.text('الأتوبيسات'), findsOneWidget);
    expect(find.text(AppStrings.jobUnassigned), findsOneWidget);
    expect(find.textContaining('✔ 1/2'), findsOneWidget);
    expect(find.text(AppStrings.jobSelfAdded), findsOneWidget);
    expect(find.text(AppStrings.jobStateDoing), findsWidgets);
  });

  testWidgets('«بتاعتي» keeps only the signed-in servant\'s jobs', (t) async {
    await _pump(t, _FakeRepo(jobs));
    await t.tap(find.text(AppStrings.jobsMine));
    await t.pumpAndSettle();
    expect(find.text('الأكل والمياه'), findsOneWidget);
    expect(find.text('تجهيز الشنطة'), findsOneWidget);
    expect(find.text('الأتوبيسات'), findsNothing);
    expect(find.text('الكشوف'), findsNothing);
  });

  testWidgets('«المفتوحة» hides finished jobs', (t) async {
    await _pump(t, _FakeRepo(jobs));
    await t.tap(find.text(AppStrings.jobsOpen));
    await t.pumpAndSettle();
    expect(find.text('الأتوبيسات'), findsNothing);
    expect(find.text('الكشوف'), findsOneWidget);
  });

  testWidgets('a servant on the job sets its state from the sheet', (t) async {
    final repo = _FakeRepo(jobs);
    await _pump(t, repo);
    await t.tap(find.text('الأكل والمياه'));
    await t.pumpAndSettle();
    await t.tap(find.text(AppStrings.jobStateDone).last);
    await t.pumpAndSettle();
    expect(repo.stateCalls, [('1', ResponsibilityState.done)]);
  });

  testWidgets('a servant on the job ticks a checklist line', (t) async {
    final repo = _FakeRepo(jobs);
    await _pump(t, repo);
    await t.tap(find.text('الأكل والمياه'));
    await t.pumpAndSettle();
    await t.tap(find.text('الوجبات'));
    await t.pumpAndSettle();
    expect(repo.itemToggles, [('i2', true)]);
  });

  testWidgets('a servant on the job saves the notes', (t) async {
    final repo = _FakeRepo(jobs);
    await _pump(t, repo);
    await t.tap(find.text('الأكل والمياه'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('job-note')), 'اشتريت المياه');
    await t.tap(find.text(AppStrings.jobSave));
    await t.pumpAndSettle();
    expect(repo.noteCalls, [('1', 'اشتريت المياه')]);
    // The sheet closes and the green toast says it was saved.
    expect(find.byKey(const Key('job-note')), findsNothing);
    expect(find.text(AppStrings.saved), findsOneWidget);
  });

  testWidgets('someone not on the job can look but not change it', (t) async {
    final repo = _FakeRepo(jobs);
    await _pump(t, repo);
    await t.tap(find.text('الأتوبيسات'));
    await t.pumpAndSettle();
    // The sheet is open and shows the job...
    expect(find.text(AppStrings.jobNotes), findsOneWidget);
    // ...without the state segments or the save button.
    expect(find.text(AppStrings.jobSave), findsNothing);
    expect(find.text(AppStrings.jobStateTodo), findsNothing);
  });

  testWidgets('the admin may remove a job, after asking', (t) async {
    final repo = _FakeRepo(jobs);
    await _pump(t, repo, admin: true);
    await t.tap(find.text('الكشوف'));
    await t.pumpAndSettle();
    await t.tap(find.text(AppStrings.jobRemove));
    await t.pumpAndSettle();
    await t.tap(find.text(AppStrings.confirm));
    await t.pumpAndSettle();
    expect(repo.removed, ['3']);
  });

  testWidgets('no jobs: an empty state, nothing else', (t) async {
    await _pump(t, _FakeRepo(const []), settle: false);
    expect(find.text(AppStrings.noJobs), findsOneWidget);
  });

  // Layout overflows fail a test by themselves, so pumping is the check.
  for (final scale in [1.0, 1.3, 1.5]) {
    testWidgets('fits a small phone at text size $scale', (t) async {
      await _pump(t, _FakeRepo(jobs), scale: scale);
      await t.tap(find.text('الأكل والمياه'));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.jobNotes), findsOneWidget);
    });
  }

  testWidgets('the bus job opens the bus setup, as a servant on it may edit',
      (t) async {
    final repo = _FakeRepo([
      EventResponsibility(
        id: 'bus',
        eventId: 'e1',
        title: 'توزيع الأتوبيسات',
        state: ResponsibilityState.todo,
        assignees: const [_me],
        isBusJob: true,
      ),
    ]);
    await _pump(t, repo);
    await t.tap(find.text('توزيع الأتوبيسات'));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.busesJobDetails), findsOneWidget);
    expect(find.text(AppStrings.busesNone), findsOneWidget);
    // On the job, so the count can be changed.
    expect(find.byIcon(Icons.add_circle_outline_rounded), findsOneWidget);
  });

  testWidgets('a required bus job has no «احذف المهمة»', (t) async {
    final repo = _FakeRepo([
      EventResponsibility(
        id: 'book',
        eventId: 'e1',
        title: 'حجز الأتوبيسات',
        state: ResponsibilityState.todo,
        isBusBooking: true,
      ),
    ]);
    await _pump(t, repo,
        admin: true, event: _event.copyWith(kind: EventKind.trip));
    await t.tap(find.text('حجز الأتوبيسات'));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.jobRemove), findsNothing);
  });

  testWidgets('removing the bus job closes the bus page too', (t) async {
    final repo = _FakeRepo([
      EventResponsibility(
        id: 'bus',
        eventId: 'e1',
        title: 'توزيع الأتوبيسات',
        state: ResponsibilityState.todo,
        isBusJob: true,
      ),
    ]);
    await _pump(t, repo, admin: true);
    await t.tap(find.text('توزيع الأتوبيسات'));
    await t.pumpAndSettle();
    await t.tap(find.text(AppStrings.busesJobDetails));
    await t.pumpAndSettle();
    // The event in this test is not a trip, so it may go.
    repo.jobs = const [];
    await t.tap(find.text(AppStrings.jobRemove));
    await t.pumpAndSettle();
    await t.tap(find.text(AppStrings.confirm));
    // The empty list animates on, so no settling: a few frames are enough.
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(AppStrings.busesJobDetails), findsNothing);
  });
}
