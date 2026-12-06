import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/features/servant_activities/prep_review_sheet.dart';

final _prep = LessonPrep(
  id: 'p1',
  servantId: 's1',
  servantName: 'مينا فايز',
  sessionId: 'x',
  sessionDate: DateTime(2026, 11, 14),
  status: 'pending',
  photos: const [],
  className: '3 ولاد',
);

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

class _Admin extends SessionController {
  _Admin() : super(auth: const _NoAuth());
  @override
  bool get isAdmin => true;
}

class _Run {
  PrepReviewResult? result;
  final reviews = <(String, String?)>[];
}

Future<_Run> _open(
  WidgetTester tester, {
  String? position,
  bool canSkip = false,
  LessonPrep? prep,
  List<PrepEvent> events = const [],
  Object? failure,
  bool asAdmin = false,
  bool allowShare = true,
}) async {
  final run = _Run();
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<SessionController?>.value(
    value: asAdmin ? _Admin() : SessionController(auth: const _NoAuth()),
    child: MaterialApp(
    theme: ThemeData(
      snackBarTheme:
          const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    ),
    home: Scaffold(
      body: Builder(
        builder: (c) => TextButton(
          onPressed: () async {
            run.result = await showPrepReviewSheet(
              c,
              prep: prep ?? _prep,
              onReview: (status, comment) async =>
                  run.reviews.add((status, comment)),
              position: position,
              canSkip: canSkip,
              allowShare: allowShare,
              loadEvents: (_) async => failure != null ? throw failure : events,
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  )));
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return run;
}

Future<void> _showComments(WidgetTester tester, int n) async {
  await tester.tap(find.text(AppStrings.prepComments(n)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a lesson prep offers sharing it as an example to the admin',
      (tester) async {
    await _open(tester, asAdmin: true);
    expect(find.text(AppStrings.sharePrep), findsOneWidget);
  });

  testWidgets('an event prep is never shared as a lesson example',
      (tester) async {
    await _open(tester, asAdmin: true, allowShare: false);
    expect(find.text(AppStrings.sharePrep), findsNothing);
  });

  testWidgets('shows who sent it, the class and the place in the run',
      (tester) async {
    await _open(tester, position: AppStrings.prepPosition(2, 7), canSkip: true);
    expect(find.text('مينا فايز'), findsOneWidget);
    expect(find.textContaining('3 ولاد'), findsOneWidget);
    expect(find.text('2 من 7'), findsOneWidget);
  });

  testWidgets('a commented prep shows the comment itself, and a fresh one none',
      (tester) async {
    await _open(
      tester,
      prep: LessonPrep(
        id: 'p2',
        servantId: 's1',
        servantName: 'مينا فايز',
        sessionId: 'x',
        sessionDate: DateTime(2026, 11, 14),
        status: 'commented',
        adminComment: 'زوّد صورة',
        photos: const [],
        className: '3 ولاد',
      ),
    );
    // The latest reads without a tap; the box for a new comment starts empty.
    expect(find.text('زوّد صورة'), findsOneWidget);
  });

  testWidgets('every comment and step is listed, oldest first', (tester) async {
    await _open(tester, events: [
      PrepEvent(
          id: '1',
          kind: 'comment',
          body: 'زوّد صورة',
          authorName: 'أبونا',
          createdAt: DateTime(2026, 11, 14, 10)),
      PrepEvent(id: '2', kind: 'resent', createdAt: DateTime(2026, 11, 15, 9)),
      PrepEvent(
          id: '3',
          kind: 'comment',
          body: 'الآية ناقصة',
          createdAt: DateTime(2026, 11, 16, 8)),
    ]);
    // Folded: only the latest comment.
    expect(find.text('الآية ناقصة'), findsOneWidget);
    expect(find.text('زوّد صورة'), findsNothing);
    await _showComments(tester, 2);
    expect(find.text('زوّد صورة'), findsOneWidget);
    expect(find.text('الآية ناقصة'), findsOneWidget);
    expect(find.text(AppStrings.prepEventResent), findsOneWidget);
    expect(find.textContaining('أبونا'), findsOneWidget);
    expect(tester.getTopLeft(find.text('زوّد صورة')).dy,
        lessThan(tester.getTopLeft(find.text('الآية ناقصة')).dy));
  });

  testWidgets('a timeline that cannot be read shows the latest comment',
      (tester) async {
    await _open(
      tester,
      failure: Exception('offline'),
      prep: LessonPrep(
        id: 'p3',
        servantId: 's1',
        servantName: 'مينا فايز',
        sessionId: 'x',
        sessionDate: DateTime(2026, 11, 14),
        status: 'commented',
        adminComment: 'زوّد صورة',
        photos: const [],
      ),
    );
    expect(find.text('زوّد صورة'), findsOneWidget);
    expect(find.text(AppStrings.retry), findsOneWidget);
  });

  testWidgets('a short prep leaves no empty space over the bar',
      (tester) async {
    await _open(tester);
    final header = tester.getBottomLeft(find.text(AppStrings.prepPending)).dy;
    final hint = tester.getTopLeft(find.text(AppStrings.prepReviewHint)).dy;
    expect(hint - header, lessThan(48));
  });

  testWidgets('steps with no comment add no comments row', (tester) async {
    await _open(tester, events: const [PrepEvent(id: '1', kind: 'accepted')]);
    expect(find.byIcon(Icons.forum_rounded), findsNothing);
  });

  testWidgets('send back needs a comment, then sends it', (tester) async {
    final run = await _open(tester);
    expect(find.text(AppStrings.prepReviewHint), findsOneWidget);
    await tester.tap(find.text(AppStrings.prepSendBack));
    await tester.pump();
    expect(run.reviews, isEmpty);
    await tester.enterText(find.byType(TextField), 'الآية ناقصة');
    await tester.pump();
    await tester.tap(find.text(AppStrings.prepSendBack));
    await tester.pump(const Duration(milliseconds: 500));
    expect(run.reviews, [('commented', 'الآية ناقصة')]);
  });

  testWidgets('a typed comment can go with the acceptance', (tester) async {
    final run = await _open(tester);
    await tester.enterText(find.byType(TextField), 'ممتاز');
    await tester.pump();
    await tester.tap(find.text(AppStrings.prepAcceptWithComment));
    await tester.pump(const Duration(milliseconds: 500));
    expect(run.reviews, [('accepted', 'ممتاز')]);
  });

  testWidgets('the bar fits a small phone with large text and a keyboard',
      (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 840);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, canSkip: true, position: AppStrings.prepPosition(1, 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a prep without a comment shows no comment box', (tester) async {
    await _open(tester);
    expect(find.text('زوّد صورة'), findsNothing);
  });

  testWidgets('skip comes back skipped and reviews nothing', (tester) async {
    final run = await _open(tester, canSkip: true);
    await tester.tap(find.text(AppStrings.skip));
    await tester.pump(const Duration(milliseconds: 500));
    expect(run.result, PrepReviewResult.skipped);
    expect(run.reviews, isEmpty);
  });

  testWidgets('accept comes back reviewed and saves it', (tester) async {
    final run = await _open(tester, canSkip: true);
    await tester.tap(find.text(AppStrings.acceptPrep));
    await tester.pump(const Duration(milliseconds: 500));
    expect(run.result, PrepReviewResult.reviewed);
    expect(run.reviews, [('accepted', null)]);
  });

  testWidgets('a single prep (not a run) has no skip and no position',
      (tester) async {
    final run = await _open(tester);
    expect(find.text(AppStrings.skip), findsNothing);
    expect(find.textContaining(' من '), findsNothing);
    // Dragging the sheet away is "closed".
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 500));
    expect(run.result, PrepReviewResult.closed);
  });
}
