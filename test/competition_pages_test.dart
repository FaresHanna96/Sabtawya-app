// «المسابقات»: the first page, making a مسابقة, its page, and one جزء.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/connectivity_service.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/class_filter_chips.dart';
import 'package:sabtawya/core/widgets/gift_widgets.dart';
import 'package:sabtawya/core/utils/app_date_utils.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/features/competitions/competition_create_screen.dart';
import 'package:sabtawya/features/competitions/competition_detail_screen.dart';
import 'package:sabtawya/features/competitions/competition_form_screen.dart';
import 'package:sabtawya/features/competitions/competition_group_screen.dart';
import 'package:sabtawya/features/competitions/competitions_screen.dart';
import 'package:sabtawya/features/competitions/gifts_tab.dart';
import 'package:sabtawya/features/competitions/hand_in_list.dart';
import 'package:sabtawya/features/competitions/missing_children_screen.dart';
import 'package:sabtawya/features/competitions/papers_tab.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/competition_server.dart' hide Row;
import 'support/keyboard.dart';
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

/// No switch: only the class c1.
PermissionSession _classServant() => PermissionSession(permissions: const {});

typedef _Map = Map<String, dynamic>;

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

  /// «إنجيل لوقا»: stage 1 held, stage 2 from this Saturday. «أعمال الرسل»
  /// comes right after it.
  void fill() => server
    ..group('g1', 'إنجيل لوقا')
    ..group('g2', 'أعمال الرسل')
    ..stage('s1', 'الأولى', group: 'g1')
    ..stage('s2', 'التانية', group: 'g1')
    ..stage('s3', 'أول مرحلة', group: 'g2')
    ..paper('p1', 'مقدمة', _iso(-2), stage: 's1', marked: {'a': 9, 'b': 5})
    ..paper('p2', 'لوقا 1', _iso(-1), stage: 's1', marked: {'a': 10})
    ..paper('p3', 'لوقا 2', _iso(0), stage: 's2')
    ..paper('p4', 'لوقا 3', _iso(1), stage: 's2')
    ..paper('p5', 'أعمال 1', _iso(2), stage: 's3');

  // Not pumpAndSettle: the empty page's picture never stops moving.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> open(WidgetTester tester,
      {SessionController? session,
      String? group,
      String? paper,
      Size size = const Size(700, 2600),
      double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: session ?? _admin,
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Directionality(textDirection: TextDirection.rtl, child: app!),
        ),
        home: const CompetitionsScreen(),
      ),
    ));
    await settle(tester);
    if (group != null) {
      await tap(tester, find.widgetWithText(GroupCard, group));
    }
    if (paper != null) {
      await tap(
          tester,
          find.byWidgetPredicate(
              (w) => w is PaperRow && w.paper.title == paper));
    }
  }

  Finder rowOf(String title) =>
      find.byWidgetPredicate((w) => w is PaperRow && w.paper.title == title);
  Finder stageCard(String name) =>
      find.byWidgetPredicate((w) => w is StageCard && w.stage.name == name);
  Finder inside(Finder where, Finder what) =>
      find.descendant(of: where, matching: what);
  Finder field(String label) => find.widgetWithText(TextFormField, label);
  Finder button(String label) => find.widgetWithText(FilledButton, label);
  final bar = find.byType(AppBar);

  Future<void> openMenu(WidgetTester tester, [Finder? where]) =>
      tap(tester, inside(where ?? bar.last, find.byIcon(Icons.more_vert)));
  Future<void> menu(WidgetTester tester, String item, [Finder? where]) async {
    await openMenu(tester, where);
    await tap(tester, find.text(item).last);
  }

  List<String> items(WidgetTester tester) => [
        for (final t in tester.widgetList<ListTile>(find.descendant(
            of: find.bySubtype<PopupMenuItem<Object>>(),
            matching: find.byType(ListTile))))
          (t.title! as Text).data!,
      ];

  Future<void> agree(WidgetTester tester) =>
      tap(tester, inside(find.byType(AlertDialog), find.byType(FilledButton)));
  Finder asked(String text) =>
      inside(find.byType(AlertDialog), find.textContaining(text));

  List<_Map> sentGroups() =>
      (server.writes.last.$2['p_setup']['groups'] as List).cast<_Map>();

  /// What was sent: «group / stage: title date, …».
  List<String> sent() => [
        for (final g in sentGroups())
          for (final s in (g['stages'] as List).cast<_Map>())
            '${g['name']} / ${s['name']}: ${[
              for (final p in (s['papers'] as List).cast<_Map>())
                '${p['title']} ${p['weekDate']}',
            ].join(', ')}',
      ];

  group('the first page', () {
    testWidgets('each مسابقة and how much is in it', (tester) async {
      fill();
      await open(tester);
      expect(find.byType(GroupCard), findsNWidgets(2));
      expect(find.text(AppStrings.competitionsOfYear), findsOneWidget);
      expect(find.text(AppStrings.competitionNewHint), findsOneWidget);
      // How far each one is, and which stage it is in now.
      final luke = find.widgetWithText(GroupCard, 'إنجيل لوقا');
      expect(inside(luke, find.text('دلوقتي: التانية')), findsOneWidget);
      expect(inside(luke, find.text('اتسجّلت درجات 2 من 4 جزء • مرحلتين')),
          findsOneWidget);
      expect(
          tester
              .widget<LinearProgressIndicator>(
                  inside(luke, find.byType(LinearProgressIndicator)))
              .value,
          0.5);
      final acts = find.widgetWithText(GroupCard, 'أعمال الرسل');
      expect(inside(acts, find.text(AppStrings.competitionNotStarted)),
          findsOneWidget);
      expect(inside(acts, find.text('لسه مفيش درجات متسجلة • مرحلة واحدة')),
          findsOneWidget);
      // No papers here: they are in the مسابقة's own page.
      expect(find.byType(PaperRow), findsNothing);
      await tap(tester, find.widgetWithText(GroupCard, 'إنجيل لوقا'));
      expect(find.byType(CompetitionGroupScreen), findsOneWidget);
    });

    testWidgets('the next جزء, one tap from its marks', (tester) async {
      fill();
      await open(tester);
      expect(find.text(nextHeading(_sat(0))), findsOneWidget);
      expect(find.text('إنجيل لوقا'), findsWidgets);
      expect(find.text('جزء 3 من 4'), findsOneWidget);
      expect(find.text('التانية من مرحلتين'), findsOneWidget);
      expect(find.text('لوقا 2'), findsOneWidget);
      expect(find.text(AppStrings.postponeWeek), findsNothing);
      await tap(tester, button(AppStrings.competitionEnterMarksOf('لوقا 2')));
      expect(find.byType(CompetitionDetailScreen), findsOneWidget);
      expect(inside(bar, find.text('لوقا 2')), findsOneWidget);
    });

    testWidgets('its Saturday became a holiday: says so and offers the week',
        (tester) async {
      fill();
      server.breaks = [
        {'break_date': _iso(0)},
      ];
      await open(tester);
      expect(find.text(AppStrings.competitionOnBreak), findsOneWidget);
      await tap(tester, find.text(AppStrings.postponeWeek));
      await agree(tester);
      expect(server.writes.single.$1, 'move_competitions');
      expect(find.text(AppStrings.competitionOnBreak), findsNothing);
    });

    testWidgets('nothing yet: one button', (tester) async {
      await open(tester, session: _general);
      expect(find.text(AppStrings.competitionsEmptyYear), findsOneWidget);
      await tap(tester, find.text(AppStrings.competitionNew));
      expect(find.byType(CompetitionCreateScreen), findsOneWidget);
    });

    testWidgets('old papers are apart, and only the admin deletes them',
        (tester) async {
      fill();
      server.paper('old', 'تجربة', _iso(-10), marked: {'a': 5});
      await open(tester, session: _general);
      expect(find.text(AppStrings.competitionsUnstaged), findsOneWidget);
      await tap(tester, rowOf('تجربة'));
      expect(inside(bar, find.byIcon(Icons.more_vert)), findsNothing);

      await open(tester);
      await tap(tester, rowOf('تجربة'));
      await openMenu(tester);
      expect(items(tester), [AppStrings.delete]);
      await tap(tester, find.text(AppStrings.delete).last);
      expect(asked('درجة واحدة'), findsOneWidget);
      await agree(tester);
      expect(server.papers.where((p) => p['id'] == 'old'), isEmpty);
      expect(find.byType(CompetitionDetailScreen), findsNothing);
    });

    testWidgets('a past year is only to read', (tester) async {
      server
        ..years = [testYear('y'), testYear('old', current: false, start: 2025)]
        ..stage('o1', 'الأولى', year: 'old')
        ..paper('o', 'قديمة', '2025-11-01',
            stage: 'o1', year: 'old', marked: {'a': 5});
      await open(tester);
      await tap(tester, find.text('2025 - 2026'));
      expect(find.text(AppStrings.competitionNew), findsNothing);
      await tap(tester, find.byType(GroupCard));
      expect(inside(bar, find.byIcon(Icons.more_vert)), findsNothing);
      expect(find.text(AppStrings.competitionNewStage), findsNothing);
      expect(find.text(AppStrings.competitionInStage), findsNothing);
      await tap(tester, rowOf('قديمة'));
      expect(find.byType(MissingChildrenScreen), findsOneWidget);
      expect(find.text(AppStrings.competitionEnterMarks), findsNothing);
    });
  });

  group('a new مسابقة', () {
    Future<void> create(WidgetTester tester, [String? name]) async {
      await open(tester);
      await tap(tester, find.text(AppStrings.competitionNew));
      if (name != null) {
        await tester.enterText(field(AppStrings.competitionName), name);
        await settle(tester);
      }
    }

    Finder more(int stage) =>
        find.byTooltip(AppStrings.competitionMorePapers).at(stage);
    Finder fewer(int stage) =>
        find.byTooltip(AppStrings.competitionFewerPapers).at(stage);

    testWidgets('only its name is typed; the rest is ready', (tester) async {
      server.breaks = [
        {'break_date': _iso(1)},
      ];
      await create(tester, 'إنجيل لوقا');
      expect(find.text(_label(0)), findsOneWidget);
      await tap(tester, button(AppStrings.competitionCreate(4)));
      expect(sent(), [
        'إنجيل لوقا / المرحلة الأولى: جزء 1 ${_iso(0)}, جزء 2 ${_iso(2)}, '
            'جزء 3 ${_iso(3)}, جزء 4 ${_iso(4)}',
      ]);
      expect(
          sentGroups().single['stages'].single['papers'].first['maxMark'], 10);
      expect(server.writes, hasLength(1));
      expect(find.byType(CompetitionCreateScreen), findsNothing);
      expect(find.widgetWithText(GroupCard, 'إنجيل لوقا'), findsOneWidget);
    });

    testWidgets('stages with − and +, the papers numbered through them',
        (tester) async {
      await create(tester, 'لوقا');
      await tap(tester, fewer(0));
      await tap(tester, fewer(0));
      await tap(tester, find.text(AppStrings.competitionAddStage));
      await tap(tester, more(1));
      await tester.enterText(field(AppStrings.competitionMaxMark), '20');
      await settle(tester);
      await tap(tester, button(AppStrings.competitionCreate(5)));
      expect(sent(), [
        'لوقا / المرحلة الأولى: جزء 1 ${_iso(0)}, جزء 2 ${_iso(1)}',
        'لوقا / المرحلة التانية: جزء 3 ${_iso(2)}, جزء 4 ${_iso(3)}, '
            'جزء 5 ${_iso(4)}',
      ]);
      expect(sentGroups().single['stages'].last['papers'].last['maxMark'], 20);
    });

    testWidgets('a جزء given a name keeps it when the number changes',
        (tester) async {
      await create(tester, 'لوقا');
      await tap(tester, find.text(AppStrings.competitionPaperDays));
      await tap(tester, find.text('جزء 1'));
      await tester.enterText(
          inside(find.byType(AlertDialog), find.byType(TextField)), 'مقدمة');
      await tester.pump();
      await agree(tester);
      for (var i = 0; i < 3; i++) {
        await tap(tester, fewer(0));
      }
      await tap(tester, more(0));
      await tap(tester, button(AppStrings.competitionCreate(2)));
      expect(sent().single, endsWith('مقدمة ${_iso(0)}, جزء 2 ${_iso(1)}'));
    });

    testWidgets('a stage added by mistake is removed', (tester) async {
      await create(tester, 'لوقا');
      expect(find.byTooltip(AppStrings.deleteStage), findsNothing);
      await tap(tester, find.text(AppStrings.competitionAddStage));
      await tap(tester, find.byTooltip(AppStrings.deleteStage).last);
      expect(button(AppStrings.competitionCreate(4)), findsOneWidget);
    });

    testWidgets('a name is needed', (tester) async {
      await create(tester);
      await tap(tester, button(AppStrings.competitionCreate(4)));
      expect(find.text(AppStrings.competitionNameRequired), findsOneWidget);
      expect(server.writes, isEmpty);
    });

    testWidgets('after the others, or before one that then waits',
        (tester) async {
      fill();
      await create(tester, 'جديدة');
      expect(find.text(_label(3)), findsOneWidget);
      expect(find.text(AppStrings.competitionWillMove), findsNothing);
      await tap(tester, find.text(_label(3)));
      Navigator.of(tester.element(find.byType(CalendarDatePicker)))
          .pop(_sat(2));
      await settle(tester);
      expect(find.text(AppStrings.competitionWillMove), findsOneWidget);
      expect(find.text('أعمال 1: ${_label(6)}'), findsOneWidget);
    });

    testWidgets('past the end of the year: says so before saving',
        (tester) async {
      server.years = [testYear('y', end: _sat(2))];
      await create(tester, 'لوقا');
      expect(find.text(AppStrings.competitionAfterYear(_label(3), _label(2))),
          findsOneWidget);
      await tap(tester, fewer(0));
      expect(find.textContaining(AppStrings.competitionAfterYearStart),
          findsNothing);
    });

    testWidgets('someone else made one meanwhile: says so, keeps the typing',
        (tester) async {
      await create(tester, 'لوقا');
      server
        ..stage('s', 'أولى')
        ..paper('p', 'غيرها', _iso(0), stage: 's')
        ..version = 2;
      await tap(tester, button(AppStrings.competitionCreate(4)));
      expect(find.text('حد تاني عدّل المسابقات. افتح الصفحة تاني'),
          findsOneWidget);
      expect(find.text('لوقا'), findsOneWidget);
      expect(find.text(_label(1)), findsOneWidget, reason: 'the free one now');
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      await tap(tester, button(AppStrings.competitionCreate(4)));
      expect(
          sent().last, startsWith('لوقا / المرحلة الأولى: جزء 1 ${_iso(1)}'));
    });

    testWidgets('needs the internet, and asks before leaving', (tester) async {
      await create(tester, 'لوقا');
      ConnectivityService.instance.markOffline();
      await tap(tester, button(AppStrings.competitionCreate(4)));
      expect(server.writes, isEmpty);
      expect(find.byType(CompetitionCreateScreen), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  group('its page', () {
    testWidgets('its own papers only, by stage', (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا');
      expect(find.byType(StageCard), findsNWidgets(2));
      // Open by themselves: the last one held and the next one.
      expect(rowOf('لوقا 1'), findsOneWidget);
      expect(rowOf('لوقا 3'), findsOneWidget);
      expect(rowOf('أعمال 1'), findsNothing);
      expect(
          inside(rowOf('مقدمة'), find.text('سلّموا 2 من 3')), findsOneWidget);
      expect(
          inside(rowOf('لوقا 2'), find.byIcon(Icons.more_vert)), findsNothing);
    });

    testWidgets('a new stage: as many papers, numbered on', (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا');
      await tap(tester, find.text(AppStrings.competitionNewStage));
      expect(find.text('المرحلة التالتة'), findsOneWidget);
      expect(find.text(_label(2)), findsOneWidget);
      // أعمال waits, and the page says so.
      expect(find.text('أعمال 1: ${_label(4)}'), findsOneWidget);
      await tap(tester, button(AppStrings.competitionCreateStage(2)));
      expect(sent()[2],
          'إنجيل لوقا / المرحلة التالتة: جزء 5 ${_iso(2)}, جزء 6 ${_iso(3)}');
      expect(sent().last, 'أعمال الرسل / أول مرحلة: أعمال 1 ${_iso(4)}');
      expect(stageCard('المرحلة التالتة'), findsOneWidget);
    });

    testWidgets('renamed, and a stage renamed', (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', session: _servant());
      await menu(tester, AppStrings.rename);
      await tester.enterText(
          inside(find.byType(AlertDialog), find.byType(TextField)), 'لوقا');
      await tester.pump();
      await agree(tester);
      expect(sentGroups().map((g) => g['name']), ['لوقا', 'أعمال الرسل']);
      expect(inside(bar, find.text('لوقا')), findsOneWidget);

      await menu(tester, AppStrings.rename, stageCard('التانية'));
      await tester.enterText(
          inside(find.byType(AlertDialog), find.byType(TextField)), 'تانية');
      await tester.pump();
      await agree(tester);
      expect(stageCard('تانية'), findsOneWidget);
    });

    testWidgets('its own levels', (tester) async {
      fill();
      await open(tester, group: 'أعمال الرسل');
      await menu(tester, AppStrings.levelsTitle);
      await tester.enterText(
          inside(find.byType(BottomSheet), find.byType(TextField)).first, '90');
      await tap(tester, button(AppStrings.save));
      expect(sentGroups().map((g) => g['levels']['first']), [85, 90]);
    });

    testWidgets('with marks only the admin deletes it, told how many',
        (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', session: _general);
      await openMenu(tester);
      expect(items(tester), [AppStrings.levelsTitle, AppStrings.rename]);

      await open(tester, group: 'إنجيل لوقا');
      await menu(tester, AppStrings.deleteCompetition);
      expect(asked('3 درجات'), findsOneWidget);
      await agree(tester);
      expect(server.writes.last.$1, 'delete_competition_group');
      expect(find.byType(CompetitionGroupScreen), findsNothing);
      expect(find.byType(GroupCard), findsOneWidget);
    });

    testWidgets('it got its first mark meanwhile: not deleted', (tester) async {
      fill();
      await open(tester, group: 'أعمال الرسل', session: _general);
      server.mark('p5', 'a', 7);
      await menu(tester, AppStrings.deleteCompetition);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(AppStrings.competitionMarkedDelete), findsOneWidget);
      expect(server.writes, isEmpty);
    });

    testWidgets('a stage with marks stays; one without goes with its papers',
        (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا');
      await openMenu(tester, stageCard('الأولى'));
      expect(
          items(tester), [AppStrings.rename, AppStrings.competitionCloseStage]);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
      await menu(tester, AppStrings.deleteStage, stageCard('التانية'));
      expect(asked('جزئين'), findsOneWidget);
      await agree(tester);
      expect(sent().map((s) => s.split(':').first),
          ['إنجيل لوقا / الأولى', 'أعمال الرسل / أول مرحلة']);
    });

    testWidgets('deleted by someone else while open', (tester) async {
      fill();
      await open(tester, group: 'أعمال الرسل');
      server.groups.removeWhere((g) => g['id'] == 'g2');
      unawaited(tester
          .state<RefreshIndicatorState>(find.byType(RefreshIndicator).last)
          .show());
      await settle(tester);
      expect(find.text(AppStrings.competitionGone), findsOneWidget);
    });
  });

  group('the gifts of each stage', () {
    Future<void> gifts(WidgetTester tester,
        {SessionController? session, bool closed = true}) async {
      fill();
      if (closed) {
        server.stages.firstWhere((s) => s['id'] == 's1')['closed_at'] =
            '2026-12-10T10:00:00Z';
      }
      server.child('d', 'دميانة',
          classId: 'c2', className: 'فصل c2', gender: 'girl');
      server.mark('p1', 'd', 9);
      await open(tester, session: session, group: 'إنجيل لوقا');
      await tap(tester, find.text(AppStrings.competitionGifts));
    }

    Finder giftOf(String name) => find.descendant(
        of: find
            .ancestor(of: find.text(name), matching: find.byType(Card))
            .first,
        matching: find.byType(GiftButton));

    testWidgets('the last stage held, only those with a level', (tester) async {
      await gifts(tester);
      expect(find.byType(GiftsTab), findsOneWidget);
      expect(find.text('أبانوب'), findsOneWidget);
      expect(find.text('بيشوي'), findsOneWidget, reason: 'مستوى تالت');
      expect(find.text('كيرلس'), findsNothing, reason: 'no papers');
      expect(find.text('دميانة'), findsOneWidget);
      expect(find.text('${AppStrings.all} 3'), findsOneWidget);
    });

    testWidgets('a searched name shows above the keyboard', (tester) async {
      await gifts(tester);
      await expectNameAboveKeyboard(tester,
          box: find.descendant(
              of: find.byType(GiftsTab), matching: find.byType(TextField)),
          text: 'دميانة',
          name: find.descendant(
              of: find.byType(Card), matching: find.text('دميانة')));
    });

    testWidgets('marked at once and sent; taken back after asking',
        (tester) async {
      await gifts(tester);
      await tap(tester, giftOf('أبانوب'));
      expect(server.writes.last.$1, 'competition_stage_gifts');
      expect(server.writes.last.$2, containsPair('stage_id', 's1'));
      expect(server.stageGifts.single['child_id'], 'a');
      expect(
          find.descendant(
              of: giftOf('أبانوب'),
              matching: find.text(AppStrings.giftReceived(false))),
          findsOneWidget);
      expect(find.text('${AppStrings.giftFilterReceived} 1'), findsOneWidget);

      await tap(tester, giftOf('أبانوب'));
      expect(find.byType(AlertDialog), findsOneWidget);
      await agree(tester);
      expect(server.stageGifts, isEmpty);
    });

    testWidgets('a girl is told in her own words', (tester) async {
      await gifts(tester);
      expect(find.byIcon(Icons.undo_rounded), findsNothing);
      await tap(tester, giftOf('دميانة'));
      expect(find.text(AppStrings.giftReceived(true)), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget,
          reason: 'a tap takes it back');
    });

    testWidgets('the filter keeps who is still waiting', (tester) async {
      await gifts(tester);
      await tap(tester, giftOf('بيشوي'));
      await tap(tester, find.text('${AppStrings.giftFilterNotYet} 2'));
      expect(find.text('بيشوي'), findsNothing);
      expect(find.text('أبانوب'), findsOneWidget);
    });

    testWidgets('a stage without marks yet says so', (tester) async {
      await gifts(tester);
      await tap(
          tester,
          find.descendant(
              of: find.byType(GiftsTab), matching: find.text('التانية')));
      expect(find.text(AppStrings.noScoresYet), findsOneWidget);
      expect(find.byType(GiftButton), findsNothing);
    });

    testWidgets('an open stage asks to be closed first', (tester) async {
      await gifts(tester, closed: false);
      expect(find.text(AppStrings.competitionGiftsStageOpen), findsOneWidget);
      expect(find.byType(GiftButton), findsNothing);
      await tap(tester, button(AppStrings.competitionCloseStage));
      expect(find.byType(AlertDialog), findsOneWidget);
      await agree(tester);
      expect(server.writes.last.$1, 'set_competition_stage_closed');
      expect(find.byType(GiftButton), findsNWidgets(3));
    });

    testWidgets('closed and opened again from the stage menu', (tester) async {
      await gifts(tester, closed: false);
      await tap(tester, find.text(AppStrings.competitionPapers));
      await openMenu(tester, stageCard('الأولى'));
      expect(items(tester), contains(AppStrings.competitionCloseStage));
      await tap(tester, find.text(AppStrings.competitionCloseStage).last);
      await agree(tester);
      expect(server.stages.first['closed_at'], isNotNull);
      expect(
          inside(stageCard('الأولى'),
              find.text(AppStrings.competitionStageClosed)),
          findsOneWidget);
      await menu(
          tester, AppStrings.competitionReopenStage, stageCard('الأولى'));
      await agree(tester);
      expect(server.stages.first['closed_at'], isNull);
    });

    testWidgets('a stage not held yet offers no closing', (tester) async {
      await gifts(tester);
      await tap(tester, find.text(AppStrings.competitionPapers));
      await openMenu(tester, stageCard('التانية'));
      expect(items(tester), isNot(contains(AppStrings.competitionCloseStage)));
    });

    testWidgets('a servant of the class marks it', (tester) async {
      await gifts(tester, session: _classServant());
      expect(find.text('دميانة'), findsNothing, reason: 'another class');
      await tap(tester, giftOf('أبانوب'));
      expect(server.stageGifts.single['child_id'], 'a');
    });

    testWidgets('a servant of the class cannot close a stage', (tester) async {
      await gifts(tester, session: _classServant(), closed: false);
      expect(find.text(AppStrings.competitionGiftsStageOpen), findsOneWidget);
      expect(button(AppStrings.competitionCloseStage), findsNothing);
    });

    test('who may mark a stage gift', () {
      final plain = PermissionSession(permissions: const {});
      expect(plain.canMarkStageGifts('c1'), isTrue, reason: 'their class');
      expect(plain.canMarkStageGifts('c2'), isFalse);
      expect(_servant().canMarkStageGifts('c2'), isTrue);
      expect(_general.canMarkStageGifts('c2'), isTrue);
      expect(_admin.canMarkStageGifts('c2'), isTrue);
    });
  });

  group('a servant of a class reads it', () {
    setUp(() => server.child('d', 'دميانة',
        classId: 'c2', className: 'فصل c2', gender: 'girl'));

    testWidgets('the first page offers nothing to change', (tester) async {
      fill();
      await open(tester, session: _classServant());
      expect(find.byType(GroupCard), findsNWidgets(2));
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(
          button(AppStrings.competitionEnterMarksOf('لوقا 2')), findsNothing);
      expect(find.text(AppStrings.competitionNewHint), findsNothing);
    });

    testWidgets('an empty year offers no new one', (tester) async {
      await open(tester, session: _classServant());
      expect(find.text(AppStrings.competitionsEmptyYear), findsOneWidget);
      expect(button(AppStrings.competitionNew), findsNothing);
    });

    testWidgets('its page: no menus, only their class', (tester) async {
      fill();
      await open(tester, session: _classServant(), group: 'إنجيل لوقا');
      expect(rowOf('لوقا 1'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.text(AppStrings.competitionInStage), findsNothing);
      await tap(tester, find.text(AppStrings.competitionsRanking));
      expect(find.text('أبانوب'), findsOneWidget);
      expect(find.text('دميانة'), findsNothing);
    });

    testWidgets('a جزء says who is missing, with no marks to enter',
        (tester) async {
      fill();
      await open(tester,
          session: _classServant(), group: 'إنجيل لوقا', paper: 'لوقا 1');
      expect(find.byType(MissingChildrenScreen), findsOneWidget);
      expect(find.byType(CompetitionDetailScreen), findsNothing);
      expect(button(AppStrings.competitionEnterMarks), findsNothing);
      expect(
          find.text(AppStrings.competitionPaperHandedIn(1, 3)), findsOneWidget);
      expect(find.text('بيشوي'), findsOneWidget);
      expect(find.text('دميانة'), findsNothing);
      expect(find.text(AppStrings.giftFilterNotYet), findsNWidgets(2));
      // Whoever handed in is there too, after whoever is left.
      expect(find.text('10 من 10'), findsOneWidget);
      expect(tester.getTopLeft(find.text('أبانوب')).dy,
          greaterThan(tester.getTopLeft(find.text('بيشوي')).dy));

      Future<void> filter(String label, int count) async {
        final tile = find.widgetWithText(HandInCount, label);
        expect(tester.widget<HandInCount>(tile).count, count);
        await tap(tester, tile);
      }

      await filter('لسه ماسلّموش', 2);
      expect(find.text('بيشوي'), findsOneWidget);
      expect(find.text('أبانوب'), findsNothing, reason: 'handed in');
      await filter('سلّموا', 1);
      expect(find.text('أبانوب'), findsOneWidget);
      expect(find.text('بيشوي'), findsNothing);

      expect(server.writes, isEmpty);
    });

    testWidgets('what each child handed in of the whole مسابقة',
        (tester) async {
      fill();
      await open(tester, session: _classServant(), group: 'إنجيل لوقا');
      expect(find.byType(HandInCard), findsNothing);
      expect(find.byType(ClassFilterChips), findsNothing, reason: 'one class');
      await tap(tester, find.text(AppStrings.competitionByChildren));
      expect(find.byType(ClassFilterChips), findsNothing);
      expect(find.byType(PaperRow), findsNothing);
      expect([
        for (final c in tester.widgetList<HandInCard>(find.byType(HandInCard)))
          '${c.child.name} ${c.status}',
      ], [
        'كيرلس 0 من 2',
        'بيشوي 1 من 2',
        'أبانوب 2 من 2'
      ], reason: 'the fewest first, and only their class');
      expect(find.text('ماسلّمش ولا جزء'), findsOneWidget);
      expect(find.textContaining('آخر جزء: مقدمة'), findsOneWidget);
      expect(find.textContaining('آخر جزء: لوقا 1'), findsOneWidget);

      expect(find.text(AppStrings.competitionShowingAll), findsOneWidget);
      await tap(tester, find.widgetWithText(HandInCount, 'ماسلّموش خالص'));
      expect(find.text(AppStrings.competitionShowingNone), findsOneWidget,
          reason: 'the line says who is listed');
      expect(find.text('كيرلس'), findsOneWidget, reason: 'none at all');
      expect(find.text('بيشوي'), findsNothing, reason: 'some is enough');
      await tap(tester, find.widgetWithText(HandInCount, 'سلّموا'));
      expect(find.text(AppStrings.competitionShowingSome), findsOneWidget);
      expect(find.text('كيرلس'), findsNothing);
      expect(find.text('بيشوي'), findsOneWidget);

      await tap(tester, find.text(AppStrings.competitionByPapers));
      expect(rowOf('لوقا 1'), findsOneWidget);
    });

    testWidgets('no children to list before the first marks', (tester) async {
      server
        ..stage('s1', 'الأولى', group: 'g1')
        ..paper('p1', 'مقدمة', _iso(0), stage: 's1');
      server.groups.first['name'] = 'إنجيل لوقا';
      await open(tester, session: _classServant(), group: 'إنجيل لوقا');
      expect(rowOf('مقدمة'), findsOneWidget);
      expect(find.text(AppStrings.competitionByChildren), findsNothing);
    });

    testWidgets('a جزء only another class handed in: all of theirs are missing',
        (tester) async {
      fill();
      server
        ..mark('p3', 'd', 8)
        ..marksOfOnly = {'a', 'b', 'c'};
      await open(tester,
          session: _classServant(), group: 'إنجيل لوقا', paper: 'لوقا 2');
      expect(
          find.text(AppStrings.competitionPaperHandedIn(0, 3)), findsOneWidget);
      expect(find.text(AppStrings.competitionPaperNoMarks), findsNothing);
      expect(find.text('دميانة'), findsNothing);
    });

    testWidgets('a جزء without marks yet does not call everyone missing',
        (tester) async {
      fill();
      await open(tester, session: _classServant(), group: 'إنجيل لوقا');
      await tap(tester, inside(stageCard('التانية'), find.text('التانية')));
      await tap(tester, rowOf('لوقا 2'));
      expect(find.text(AppStrings.competitionPaperNoMarks), findsOneWidget);
      expect(find.byType(HandInCount), findsNothing);
      expect(find.textContaining('الجزء ده سلّمه'), findsNothing);
      expect(find.text('بيشوي'), findsNothing);
    });

    test('who opens it, and whose marks they read', () {
      final plain = _classServant();
      expect(plain.canSeeCompetitions, isTrue);
      expect(plain.canManageCompetitions, isFalse);
      expect(plain.seesCompetitionClass('c1'), isTrue);
      expect(plain.seesCompetitionClass('c2'), isFalse);
      expect(plain.competitionClassIds, {'c1'});

      final noClass =
          PermissionSession(permissions: const {}, served: const {});
      expect(noClass.canSeeCompetitions, isFalse);

      final allClasses = PermissionSession();
      expect(allClasses.canManageCompetitions, isFalse);
      expect(allClasses.seesCompetitionClass('c2'), isTrue);
      for (final s in [allClasses, _servant(), _general, _admin]) {
        expect(s.canSeeCompetitions, isTrue);
        expect(s.competitionClassIds, isNull);
      }
    });
  });

  testWidgets('every page fits a small phone with big text', (tester) async {
    const size = Size(320, 640);
    fill();
    server.breaks = [
      {'break_date': _iso(0)},
    ];
    await open(tester, size: size, textScale: 1.3);
    await tap(tester, find.text(AppStrings.competitionNew));
    final days = find.text(AppStrings.competitionPaperDays);
    await tester.dragUntilVisible(
        days, find.byType(ListView).last, const Offset(0, -150));
    await tester.ensureVisible(days.first);
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tap(tester, days.first);
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(CompetitionCreateScreen), findsOneWidget);

    server.breaks = [];
    await open(tester, size: size, textScale: 1.3);
    await tap(tester, button(AppStrings.competitionEnterMarksOf('لوقا 2')));
    await menu(tester, AppStrings.edit);
    expect(tester.takeException(), isNull);
    expect(find.byType(CompetitionFormScreen), findsOneWidget);

    server.stages.firstWhere((s) => s['id'] == 's1')['closed_at'] =
        '2026-12-10T10:00:00Z';
    await open(tester, size: size, textScale: 1.3, group: 'إنجيل لوقا');
    expect(tester.takeException(), isNull);
    await tap(tester, find.text(AppStrings.competitionGifts));
    expect(tester.takeException(), isNull);
    expect(find.byType(GiftButton), findsWidgets);
  });

  group('one جزء', () {
    testWidgets('added to a stage with everything filled', (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا');
      await tap(
          tester,
          inside(
              stageCard('التانية'), find.text(AppStrings.competitionInStage)));
      expect(find.byType(CompetitionFormScreen), findsOneWidget);
      expect(find.text('جزء 5'), findsOneWidget);
      expect(find.text(_label(2)), findsOneWidget);
      expect(find.text('أعمال 1: ${_label(3)}'), findsOneWidget);
      await tap(tester, button(AppStrings.save));
      expect(sent()[1], endsWith('جزء 5 ${_iso(2)}'));
      expect(rowOf('جزء 5'), findsOneWidget);
    });

    testWidgets('edited from its own page, which shows the new name',
        (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', paper: 'لوقا 2');
      expect(find.text('${_label(0)} • الدرجة من 10'), findsOneWidget);
      await menu(tester, AppStrings.edit);
      await tester.enterText(field(AppStrings.paperName), 'الميلاد');
      await tester.enterText(field(AppStrings.competitionMaxMark), '20');
      await tap(tester, button(AppStrings.save));
      expect(sent()[1],
          'إنجيل لوقا / التانية: الميلاد ${_iso(0)}, لوقا 3 ${_iso(1)}');
      expect(inside(bar, find.text('الميلاد')), findsOneWidget);
      expect(find.text('${_label(0)} • الدرجة من 20'), findsOneWidget);
    });

    testWidgets('on another Saturday, told what moves', (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', paper: 'لوقا 2');
      await menu(tester, AppStrings.edit);
      await tap(tester, find.text(_label(0)));
      Navigator.of(tester.element(find.byType(CalendarDatePicker)))
          .pop(_sat(1));
      await settle(tester);
      expect(find.text('لوقا 3: ${_label(2)}'), findsOneWidget);
      expect(find.text('أعمال 1: ${_label(3)}'), findsOneWidget);
    });

    testWidgets('a name is needed, and its day stays once it has marks',
        (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', paper: 'لوقا 1');
      await menu(tester, AppStrings.edit);
      expect(find.text(AppStrings.competitionDateLocked), findsOneWidget);
      await tap(tester, find.text(_label(-1)));
      expect(find.byType(CalendarDatePicker), findsNothing);
      await tester.enterText(field(AppStrings.paperName), ' ');
      await tap(tester, button(AppStrings.save));
      expect(find.text(AppStrings.paperNameRequired), findsOneWidget);
      expect(server.writes, isEmpty);
    });

    testWidgets('a week later, with every one after it and the next مسابقة',
        (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', paper: 'لوقا 2');
      await openMenu(tester);
      expect(items(tester), [
        AppStrings.edit,
        AppStrings.postponeWeek,
        AppStrings.advanceWeek,
        AppStrings.delete,
      ]);
      await tap(tester, find.text(AppStrings.postponeWeek).last);
      expect(asked(_label(1)), findsOneWidget);
      expect(asked('«أعمال الرسل»'), findsOneWidget);
      await agree(tester);
      expect(server.writes.single.$2['p_moves'], hasLength(3));
      expect(find.text('${_label(1)} • الدرجة من 10'), findsOneWidget);
    });

    testWidgets('a week earlier only onto a free Saturday', (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', paper: 'لوقا 2');
      await menu(tester, AppStrings.advanceWeek);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(AppStrings.competitionWeekTaken), findsOneWidget);
    });

    testWidgets('deleted without marks by anyone, with marks by the admin',
        (tester) async {
      fill();
      await open(tester,
          group: 'إنجيل لوقا', paper: 'لوقا 1', session: _servant());
      await openMenu(tester);
      expect(items(tester), [AppStrings.edit]);

      await open(tester,
          group: 'إنجيل لوقا', paper: 'لوقا 2', session: _servant());
      await menu(tester, AppStrings.delete);
      await agree(tester);
      expect(sent()[1], 'إنجيل لوقا / التانية: لوقا 3 ${_iso(1)}');
      expect(find.byType(CompetitionDetailScreen), findsNothing);
      expect(rowOf('لوقا 2'), findsNothing);

      await open(tester, group: 'إنجيل لوقا', paper: 'لوقا 1');
      await menu(tester, AppStrings.delete);
      expect(asked('درجة واحدة'), findsOneWidget);
      await agree(tester);
      expect(server.papers.where((p) => p['id'] == 'p2'), isEmpty);
    });

    testWidgets('nothing in the menu works offline', (tester) async {
      fill();
      await open(tester, group: 'إنجيل لوقا', paper: 'لوقا 2');
      ConnectivityService.instance.markOffline();
      await menu(tester, AppStrings.postponeWeek);
      expect(find.text(AppStrings.needsConnection), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });
}
