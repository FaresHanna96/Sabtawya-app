// The papers tab of «المسابقات»: stages, adding and changing papers, moving a
// week, and what a past year leaves out.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/connectivity_service.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_date_utils.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/features/competitions/competition_detail_screen.dart';
import 'package:sabtawya/features/competitions/competition_form_screen.dart';
import 'package:sabtawya/features/competitions/competitions_screen.dart';
import 'package:sabtawya/features/competitions/missing_children_screen.dart';
import 'package:sabtawya/features/competitions/papers_tab.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/competition_server.dart' hide Row;
import 'support/permission_session.dart';

/// The coming Saturday (today, on a Saturday), [weeks] later.
DateTime _sat(int weeks) {
  final s = AppDateUtils.nextSaturday();
  return DateTime(s.year, s.month, s.day + 7 * weeks);
}

String _iso(int weeks) => AppDateUtils.toIsoDate(_sat(weeks));
String _label(int weeks) => AppDateUtils.formatWeekdayMonth(_sat(weeks));

final _admin = PermissionSession(role: AppRole.admin);
final _general = PermissionSession(role: AppRole.generalServant);
PermissionSession _servant() => PermissionSession(permissions: const {
      ServantPermission.viewAllClasses,
      ServantPermission.competitions,
    });

void main() {
  late CompetitionServer server;

  setUp(() {
    server = CompetitionServer()
      ..child('a', 'أبانوب')
      ..child('b', 'بيشوي')
      ..child('c', 'كيرلس');
  });
  tearDown(() async {
    ConnectivityService.instance.markOnline();
    await server.dispose();
  });

  /// Stage 1 held, stage 2 from this Saturday, stage 3 later.
  void fill() => server
    ..stage('s1', 'الأولى')
    ..stage('s2', 'التانية')
    ..stage('s3', 'التالتة')
    ..paper('p1', 'مقدمة', _iso(-2), stage: 's1', marked: {'a': 9, 'b': 5})
    ..paper('p2', 'لوقا 1', _iso(-1), stage: 's1', marked: {'a': 10})
    ..paper('p3', 'لوقا 2', _iso(0), stage: 's2')
    ..paper('p4', 'لوقا 3', _iso(1), stage: 's2')
    ..paper('p5', 'لوقا 4', _iso(2), stage: 's3');

  // Not pumpAndSettle: the empty page's picture never stops moving.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(WidgetTester tester, [SessionController? session]) async {
    tester.view.physicalSize = const Size(700, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: session ?? _admin,
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: const CompetitionsScreen(),
      ),
    ));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Finder rowOf(String title) => find.byWidgetPredicate(
      (w) => w is PaperRow && w.paper.title == title);
  Finder stageCard(String name) =>
      find.byWidgetPredicate((w) => w is StageCard && w.stage.name == name);
  Finder inside(Finder where, Finder what) =>
      find.descendant(of: where, matching: what);

  Future<void> menu(WidgetTester tester, Finder where, String item) async {
    await tap(tester, inside(where, find.byIcon(Icons.more_vert)).first);
    await tap(tester, find.text(item).last);
  }

  bool menuHas(WidgetTester tester, String item) {
    final found = find.ancestor(
        of: find.text(item), matching: find.bySubtype<PopupMenuItem<Object>>());
    return found.evaluate().isNotEmpty &&
        tester.widget<PopupMenuItem<Object>>(found.first).enabled;
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Map<String, dynamic> sentSetup() =>
      server.writes.last.$2['p_setup'] as Map<String, dynamic>;

  /// What was sent: stage → «title date».
  Map<String, List<String>> sentPapers() => {
        for (final s in (sentSetup()['stages'] as List).cast<Map<String, dynamic>>())
          s['name'] as String: [
            for (final p in (s['papers'] as List).cast<Map<String, dynamic>>())
              '${p['title']} ${p['weekDate']}',
          ],
      };

  group('nothing yet', () {
    testWidgets('the first paper, its stage and its Saturday in one save',
        (tester) async {
      server.breaks = [
        {'break_date': _iso(0)},
      ];
      await open(tester);
      expect(find.text(AppStrings.competitionsEmptyYear), findsOneWidget);
      await tap(tester, find.text(AppStrings.addCompetition));

      // The coming Saturday is a holiday: the next one is offered.
      expect(find.textContaining(_label(1)), findsWidgets);
      await tester.enterText(field(AppStrings.competitionTitle), 'مقدمة');
      await tester.enterText(
          field(AppStrings.competitionStageName), 'المرحلة الأولى');
      await tap(tester, find.text(AppStrings.save));

      expect(server.writes, hasLength(1));
      expect(sentPapers(), {
        'المرحلة الأولى': ['مقدمة ${_iso(1)}'],
      });
      expect(find.byType(CompetitionFormScreen), findsNothing);
      expect(rowOf('مقدمة'), findsOneWidget);
    });

    testWidgets('a past year alone has nothing to add', (tester) async {
      server
        ..years = [testYear('y'), testYear('old', current: false, start: 2025)]
        ..stage('o', 'قديمة', year: 'old')
        ..paper('o1', 'زمان', '2025-10-25',
            stage: 'o', year: 'old', marked: {'a': 4}, className: 'فصل');
      await open(tester);
      await tap(tester, find.text('2025 - 2026'));
      expect(rowOf('زمان'), findsOneWidget);
      expect(find.text(AppStrings.addCompetition), findsNothing);
      expect(find.text(AppStrings.competitionInStage), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.text(AppStrings.postponeWeek), findsNothing);
      expect(find.text(AppStrings.edit), findsNothing);
      // Its marks are closed: a tap shows who handed in, with nothing to save.
      await tap(tester, rowOf('زمان'));
      expect(find.byType(CompetitionDetailScreen), findsNothing);
      expect(find.byType(MissingChildrenScreen), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('the list', () {
    testWidgets('stages, how many handed in, and which are open',
        (tester) async {
      fill();
      await open(tester);
      expect(inside(rowOf('مقدمة'), find.text('سلّموا 2 من 3')), findsOneWidget);
      expect(inside(rowOf('لوقا 1'), find.text('سلّموا 1 من 3')), findsOneWidget);
      // The stage with the next paper and the latest marked one are open.
      expect(rowOf('لوقا 2'), findsOneWidget);
      expect(rowOf('لوقا 4'), findsNothing);
      expect(inside(stageCard('الأولى'), find.text('من 20')), findsOneWidget);
      await tap(tester, find.text('التالتة'));
      expect(rowOf('لوقا 4'), findsOneWidget);
      // Only one year has papers: nothing to choose.
      expect(find.byType(ChoiceChip), findsNothing);
    });

    testWidgets('a tap opens the marks', (tester) async {
      fill();
      await open(tester);
      await tap(tester, find.text('مقدمة'));
      expect(find.byType(CompetitionDetailScreen), findsOneWidget);
    });

    testWidgets('papers outside the stages are apart', (tester) async {
      fill();
      server.paper('u', 'تجربة', _iso(5));
      await open(tester);
      expect(
          inside(find.byKey(const ValueKey('unstaged')), rowOf('تجربة')),
          findsOneWidget);
      expect(find.text(AppStrings.competitionsUnstaged), findsOneWidget);
    });

    testWidgets('the levels, and changing them', (tester) async {
      fill();
      await open(tester);
      expect(find.text('اول من 85% • تانى من 50% • تالت من 1%'), findsOneWidget);
      await tap(tester, find.text(AppStrings.edit));
      await tester.enterText(find.byType(TextField).first, '90');
      await tap(tester, find.text(AppStrings.save));
      expect(find.text('اول من 90% • تانى من 50% • تالت من 1%'), findsOneWidget);
    });
  });

  group('adding', () {
    for (final (who, session) in [
      ('the admin', () => _admin),
      ('a general servant', () => _general),
      ('a servant with the permission', _servant),
    ]) {
      testWidgets('$who adds to a stage from its card', (tester) async {
        fill();
        await open(tester, session());
        await tap(
            tester,
            inside(stageCard('التانية'),
                find.text(AppStrings.competitionInStage)));
        await tester.enterText(field(AppStrings.competitionTitle), 'جديدة');
        await settle(tester);
        // Its Saturday, and the paper it pushes, before saving.
        expect(find.textContaining(_label(2)), findsOneWidget);
        expect(find.textContaining('لوقا 4'), findsOneWidget);
        await tap(tester, find.text(AppStrings.save));
        expect(sentPapers(), {
          'الأولى': ['مقدمة ${_iso(-2)}', 'لوقا 1 ${_iso(-1)}'],
          'التانية': [
            'لوقا 2 ${_iso(0)}',
            'لوقا 3 ${_iso(1)}',
            'جديدة ${_iso(2)}',
          ],
          'التالتة': ['لوقا 4 ${_iso(3)}'],
        });
      });
    }

    testWidgets('with a new stage, in one save', (tester) async {
      fill();
      await open(tester);
      await tap(tester, find.text(AppStrings.addCompetition));
      await tester.enterText(field(AppStrings.competitionTitle), 'لوقا 5');
      await tap(tester, find.byType(DropdownButtonFormField<String>));
      await tap(tester, find.text(AppStrings.competitionNewStage).last);
      await tester.enterText(field(AppStrings.competitionStageName), 'الرابعة');
      await tap(tester, find.text(AppStrings.save));
      expect(server.writes, hasLength(1));
      expect(sentPapers()['الرابعة'], ['لوقا 5 ${_iso(3)}']);
    });

    testWidgets('a name is needed', (tester) async {
      fill();
      await open(tester);
      await tap(tester, find.text(AppStrings.addCompetition));
      await tap(tester, find.text(AppStrings.save));
      expect(find.text(AppStrings.competitionTitleRequired), findsOneWidget);
      expect(server.writes, isEmpty);
    });

    testWidgets('its turn already gone: that Saturday or the coming one',
        (tester) async {
      server
        ..stage('s1', 'الأولى')
        ..paper('p1', 'مقدمة', _iso(-5), stage: 's1', marked: {'a': 9});
      await open(tester);
      await tap(tester, find.text(AppStrings.addCompetition));
      await tester.enterText(field(AppStrings.competitionTitle), 'لوقا 1');
      expect(find.widgetWithText(ChoiceChip, _label(0)), findsOneWidget);
      await tap(tester, find.widgetWithText(ChoiceChip, _label(-4)));
      await tap(tester, find.text(AppStrings.save));
      expect(sentPapers()['الأولى']!.last, 'لوقا 1 ${_iso(-4)}');
    });

    testWidgets('someone else saved meanwhile: says so, keeps the typing',
        (tester) async {
      fill();
      await open(tester);
      await tap(tester, find.text(AppStrings.addCompetition));
      await tester.enterText(field(AppStrings.competitionTitle), 'لوقا 5');
      server.version++;
      await tap(tester, find.text(AppStrings.save));
      expect(find.text('حد تاني عدّل المسابقات. افتح الصفحة تاني'),
          findsOneWidget);
      expect(find.text('لوقا 5'), findsOneWidget);
      expect(find.byType(CompetitionFormScreen), findsOneWidget);
    });

    testWidgets('leaving with something typed asks first', (tester) async {
      fill();
      await open(tester);
      await tap(tester, find.text(AppStrings.addCompetition));
      await tester.enterText(field(AppStrings.competitionTitle), 'لوقا 5');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(AppStrings.unsavedChangesBody), findsOneWidget);
    });

    testWidgets('needs the internet', (tester) async {
      fill();
      await open(tester);
      ConnectivityService.instance.markOffline();
      await tap(tester, find.text(AppStrings.addCompetition));
      expect(find.text(AppStrings.needsConnection), findsOneWidget);
      expect(find.byType(CompetitionFormScreen), findsNothing);
    });
  });

  group('changing a paper', () {
    testWidgets('its name and full mark', (tester) async {
      fill();
      await open(tester);
      await menu(tester, rowOf('لوقا 3'), AppStrings.edit);
      await tester.enterText(field(AppStrings.competitionTitle), 'لوقا ٣');
      await tester.enterText(field(AppStrings.competitionMaxMark), '20');
      await tap(tester, find.text(AppStrings.save));
      final paper = (sentSetup()['stages'] as List)[1]['papers'][1];
      expect(paper, {
        'id': 'p4',
        'title': 'لوقا ٣',
        'maxMark': 20,
        'weekDate': _iso(1),
      });
    });

    testWidgets('earlier or later swaps the dates, never past marks',
        (tester) async {
      fill();
      await open(tester);
      await tap(tester,
          inside(rowOf('لوقا 2'), find.byIcon(Icons.more_vert)).first);
      expect(menuHas(tester, AppStrings.moveEarlier), isFalse);
      expect(menuHas(tester, AppStrings.moveLater), isTrue);
      await tap(tester, find.text(AppStrings.moveLater));
      expect(sentPapers()['التانية'],
          ['لوقا 3 ${_iso(0)}', 'لوقا 2 ${_iso(1)}']);

      await tap(tester,
          inside(rowOf('لوقا 1'), find.byIcon(Icons.more_vert)).first);
      expect(menuHas(tester, AppStrings.moveEarlier), isFalse);
    });

    testWidgets('the first Saturday is locked once something has marks',
        (tester) async {
      fill();
      await open(tester);
      await menu(tester, rowOf('مقدمة'), AppStrings.edit);
      expect(find.text(AppStrings.competitionDateLocked), findsOneWidget);
      expect(find.byIcon(Icons.edit_calendar_outlined), findsNothing);
    });

    testWidgets('without marks it is removed from its stage', (tester) async {
      fill();
      await open(tester, _servant());
      await menu(tester, rowOf('لوقا 2'), AppStrings.delete);
      await tap(tester, find.widgetWithText(FilledButton, AppStrings.delete));
      expect(sentPapers()['التانية'], ['لوقا 3 ${_iso(1)}']);
    });

    testWidgets('with marks only the admin deletes it', (tester) async {
      fill();
      await open(tester, _servant());
      await tap(
          tester, inside(rowOf('مقدمة'), find.byIcon(Icons.more_vert)).first);
      expect(find.text(AppStrings.delete), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      await open(tester, _admin);
      await menu(tester, rowOf('مقدمة'), AppStrings.delete);
      expect(
          find.text(AppStrings.confirmDeleteCompetition), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, AppStrings.delete));
      expect(server.papers.map((p) => p['id']), isNot(contains('p1')));
    });
  });

  group('changing a stage', () {
    testWidgets('its name', (tester) async {
      fill();
      await open(tester);
      await menu(tester, stageCard('الأولى'), AppStrings.renameStage);
      await tester.enterText(find.byType(TextField), 'البداية');
      await tap(tester, find.widgetWithText(FilledButton, AppStrings.save));
      expect(sentPapers().keys, ['البداية', 'التانية', 'التالتة']);
    });

    testWidgets('removed only without marks, with its papers', (tester) async {
      fill();
      await open(tester);
      await tap(tester,
          inside(stageCard('الأولى'), find.byIcon(Icons.more_vert)).first);
      expect(menuHas(tester, AppStrings.moveLater), isFalse);
      expect(find.text(AppStrings.delete), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      await menu(tester, stageCard('التالتة'), AppStrings.delete);
      await tap(tester, find.widgetWithText(FilledButton, AppStrings.delete));
      expect(sentPapers().keys, ['الأولى', 'التانية']);
    });

    testWidgets('not removed when papers were added to it meanwhile',
        (tester) async {
      fill();
      await open(tester);
      server.paper('p6', 'لوقا 5', _iso(3), stage: 's3');
      await menu(tester, stageCard('التالتة'), AppStrings.delete);
      await tap(tester, find.widgetWithText(FilledButton, AppStrings.delete));
      expect(server.writes, isEmpty);
      expect(find.text(AppStrings.competitionsChanged), findsOneWidget);
      // The page shows what is there now.
      await tap(tester, find.text('التالتة'));
      expect(rowOf('لوقا 5'), findsOneWidget);
    });

    testWidgets('a paper marked or gone meanwhile is not moved',
        (tester) async {
      fill();
      await open(tester);
      server.papers.removeWhere((p) => p['id'] == 'p4');
      await menu(tester, rowOf('لوقا 3'), AppStrings.moveEarlier);
      expect(server.writes, isEmpty);
      expect(find.text(AppStrings.competitionsChanged), findsOneWidget);
    });
  });

  group('the next paper', () {
    Finder card() => find.byKey(const ValueKey('next-paper'));

    testWidgets('says when, in one short line', (tester) async {
      fill();
      await open(tester);
      final today = AppDateUtils.isSameDay(_sat(0), DateTime.now());
      expect(
          inside(
              card(),
              find.text(today
                  ? AppStrings.competitionToday
                  : AppStrings.competitionThisSaturday)),
          findsOneWidget);
    });

    testWidgets('further away it is only the next one', (tester) async {
      server
        ..stage('s1', 'الأولى')
        ..paper('p1', 'لوقا 1', _iso(2), stage: 's1');
      await open(tester);
      expect(inside(card(), find.text(AppStrings.competitionNext)),
          findsOneWidget);
    });

    testWidgets('a week later, with every one after it', (tester) async {
      fill();
      await open(tester);
      expect(inside(card(), find.text('لوقا 2')), findsOneWidget);
      await tap(tester, find.text(AppStrings.postponeWeek));
      expect(
        find.text('لوقا 2 وكل اللي بعدها هيتأخروا أسبوع. '
            'لوقا 2 هتبقى ${_label(1)}.'),
        findsOneWidget,
      );
      expect(server.writes, isEmpty);
      await tap(tester,
          find.widgetWithText(FilledButton, AppStrings.postponeWeek));
      final (name, body) = server.writes.single;
      expect(name, 'move_competitions');
      expect([for (final m in body['p_moves'] as List) (m['id'], m['to'])],
          [('p3', _iso(1)), ('p4', _iso(2)), ('p5', _iso(3))]);
    });

    testWidgets('a week earlier only with a free Saturday', (tester) async {
      fill();
      await open(tester);
      await tap(tester, inside(card(), find.byIcon(Icons.more_vert)));
      expect(menuHas(tester, AppStrings.advanceWeek), isFalse);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      await tap(tester, find.text(AppStrings.postponeWeek));
      await tap(tester,
          find.widgetWithText(FilledButton, AppStrings.postponeWeek));
      await menu(tester, card(), AppStrings.advanceWeek);
      await tap(
          tester, find.widgetWithText(FilledButton, AppStrings.advanceWeek));
      expect(
          [
            for (final m in server.writes.last.$2['p_moves'] as List)
              m['to'],
          ],
          [_iso(0), _iso(1), _iso(2)]);
    });

    testWidgets('on a holiday says so', (tester) async {
      fill();
      server.breaks = [
        {'break_date': _iso(0)},
      ];
      await open(tester);
      expect(find.text(AppStrings.competitionOnBreak), findsOneWidget);
    });
  });
}
