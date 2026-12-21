// The app's one search: pages, classes, children and servants together.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/home/more_entries.dart';
import 'package:sabtawya/features/search/app_search.dart';
import 'package:sabtawya/features/search/recent_children.dart';
import 'package:sabtawya/features/search/search_match.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _names = [
  'مينا سمير عادل',
  'مينا رأفت',
  'يوسف مينا نبيل',
  'مينا عماد فوزي',
  'رحاب مينا',
  'مينا جرجس',
  'مينا وجدي',
  'كريستينا هاني',
];

void main() {
  group('matching', () {
    test('every word, in any order, whatever the spelling', () {
      expect(matchesWords('مينا سمير عادل', searchWords('مينا عادل')), isTrue);
      expect(matchesWords('مينا سمير عادل', searchWords('عادل مينا')), isTrue);
      expect(matchesWords('مارينا أشرف', searchWords('اشرف')), isTrue);
      expect(matchesWords('مينا رأفت', searchWords('مينا عادل')), isFalse);
      expect(matchesWords(null, searchWords('مينا')), isFalse);
      expect(matchesWords('مينا', searchWords('  ')), isFalse);
    });

    test('the matched parts are marked and the name stays whole', () {
      expect(matchedPieces('مينا سمير عادل', searchWords('مينا عادل')), [
        ('مينا', true),
        (' سمير ', false),
        ('عادل', true),
      ]);
      expect(matchedPieces('مارينا أشرف', searchWords('اشرف')),
          [('مارينا ', false), ('أشرف', true)]);
      // Diacritics have no letter in the compared form.
      expect(matchedPieces('مِينا رأفت', searchWords('مينا')),
          [('مِينا', true), (' رأفت', false)]);
      expect(matchedPieces('مينا', const []), [('مينا', false)]);
      expect(matchedPieces('', searchWords('مينا')), isEmpty);
    });
  });

  group('the search', () {
    late SupabaseClient client;
    late bool offline;

    setUp(() {
      offline = false;
      client = SupabaseClient(
        'https://example.supabase.co',
        'key',
        httpClient: MockClient((request) async {
          if (offline) throw http.ClientException('offline');
          final path = request.url.path;
          final body = path.endsWith('/children')
              ? [
                  for (final (i, name) in _names.indexed)
                    {
                      'id': 'k$i',
                      'class_id': 'c1',
                      'full_name': name,
                      'gender': 'boy',
                      'is_active': true,
                      'mobile': '0100000000$i',
                    },
                ]
              : path.endsWith('/profiles')
                  ? [
                      {
                        'id': 's1',
                        'full_name': 'مينا عادل',
                        'role': 'servant',
                        'is_active': true,
                        'mobile': '01200000000',
                      },
                    ]
                  : <Object>[];
          return http.Response.bytes(
            utf8.encode(jsonEncode(body)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
        postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      Db.testClient = client;
    });

    tearDown(() async {
      Db.testClient = null;
      await client.dispose();
    });

    Future<List<String>> open(
      WidgetTester tester, {
      MoreRole role = MoreRole.admin,
      bool competitions = false,
    }) async {
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showSearch<void>(
                context: context,
                delegate: AppSearchDelegate(
                  classes: const [
                    ClassOverview(
                      classId: 'c1',
                      className: '5 ولاد',
                      patronName: 'مار مينا',
                      sortOrder: 1,
                      isActive: true,
                      activeChildren: 8,
                      boysCount: 8,
                      girlsCount: 0,
                      servantsCount: 1,
                    ),
                  ],
                  isAdmin: role == MoreRole.admin,
                  role: role,
                  competitions: competitions,
                  onOpenPage: (_, e) => opened.add(e.id),
                  recent: RecentChildren.memory(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await _settle(tester);
      return opened;
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await _settle(tester);
    }

    testWidgets('finds a page by its name or an everyday word, and opens it',
        (tester) async {
      final opened = await open(tester);
      await type(tester, 'رحلات');
      expect(find.text(AppStrings.searchPages), findsOneWidget);
      await tester.tap(find.text(AppStrings.events));
      expect(opened, ['events']);

      await type(tester, 'غياب');
      expect(find.text(AppStrings.absenceFollowUp), findsOneWidget);
      await type(tester, 'كلمة السر');
      expect(find.text(AppStrings.settingsTitle), findsOneWidget);
    });

    testWidgets('classes, children and servants come together', (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester);
      await type(tester, 'مينا');
      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(top(AppStrings.classesNav),
          lessThan(top('${AppStrings.childrenNav} (7)')));
      expect(top('${AppStrings.childrenNav} (7)'),
          lessThan(top(AppStrings.servantsTitle)));

      // Five children, then the rest on request.
      expect(find.text('مينا وجدي'), findsNothing);
      await tester.tap(find.text(AppStrings.searchShowAll(7)));
      await tester.pump();
      expect(find.text('مينا وجدي'), findsOneWidget);
      expect(find.text(AppStrings.searchShowAll(7)), findsNothing);

      // Another search is short again.
      await type(tester, 'مين');
      expect(find.text('مينا وجدي'), findsNothing);
    });

    testWidgets('a name with the father’s left out', (tester) async {
      await open(tester);
      await type(tester, 'مينا عادل');
      expect(find.text('مينا سمير عادل'), findsOneWidget);
      expect(find.text('مينا رأفت'), findsNothing);
    });

    testWidgets('a mobile still finds the child', (tester) async {
      await open(tester);
      await type(tester, '01000000007');
      expect(find.text('كريستينا هاني'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
    });

    testWidgets('a class servant finds neither admin pages nor servants',
        (tester) async {
      await open(tester, role: MoreRole.servant);
      await type(tester, 'دعوات');
      expect(find.text(AppStrings.servantsTitle), findsNothing);
      await type(tester, 'مسابقة');
      expect(find.text(AppStrings.competitions), findsNothing);
      await type(tester, 'مينا عادل');
      expect(find.byType(ListTile), findsOneWidget); // the child only
    });

    testWidgets('a servant who may open «المسابقات» finds it', (tester) async {
      await open(tester, role: MoreRole.servant, competitions: true);
      await type(tester, 'مسابقة');
      expect(find.text(AppStrings.competitions), findsOneWidget);
    });

    testWidgets('nothing found says what to try', (tester) async {
      await open(tester);
      await type(tester, 'شنطة');
      expect(find.text(AppStrings.searchNothing('شنطة')), findsOneWidget);
      expect(find.text(AppStrings.searchNothingHint), findsOneWidget);
      await type(tester, 'ش');
      expect(find.text(AppStrings.searchHint), findsOneWidget);
    });

    testWidgets('pages are found even when the children cannot load',
        (tester) async {
      offline = true;
      await open(tester);
      await type(tester, 'رحلات');
      expect(find.text(AppStrings.events), findsOneWidget);
      // The failure takes a moment; the pages did not wait for it.
      await tester.pump(const Duration(seconds: 10));
      await _settle(tester);
      expect(find.text(AppStrings.somethingWentWrong), findsOneWidget);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      for (final text in ['مينا', 'ال', 'شنطة', '']) {
        await type(tester, text);
        expect(tester.takeException(), isNull, reason: text);
      }
    });
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
