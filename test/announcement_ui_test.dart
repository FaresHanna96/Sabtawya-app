import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/class_filter_chips.dart';
import 'package:sabtawya/data/models/announcement.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/features/announcements/announcement_card.dart';
import 'package:sabtawya/features/announcements/announcement_reads_sheet.dart';
import 'package:sabtawya/features/announcements/audience_selector.dart';
import 'package:sabtawya/features/announcements/servant_picker_sheet.dart';

Profile _p(String id, String name, {String role = 'servant'}) =>
    Profile.fromMap(
        {'id': id, 'full_name': name, 'role': role, 'is_active': true});

/// A narrow phone, optionally with large text.
Future<void> _pump(
  WidgetTester t,
  Widget child, {
  double textScale = 1,
}) async {
  t.view.physicalSize = const Size(320, 700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(body: child),
  ));
  await t.pumpAndSettle();
}

class _Selector extends StatefulWidget {
  const _Selector();

  @override
  State<_Selector> createState() => _SelectorState();
}

class _SelectorState extends State<_Selector> {
  var audience = AnnouncementAudience.all;
  var general = false;
  final classIds = <String>{};

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: AudienceSelector(
          audience: audience,
          onAudience: (a) => setState(() => audience = a),
          includeGeneral: general,
          onIncludeGeneral: (v) => setState(() => general = v),
          classes: const [
            ClassFilterOption(id: 'b3', name: '3 ولاد'),
            ClassFilterOption(id: 'g3', name: '3 بنات'),
          ],
          classIds: classIds,
          onToggleClass: (id) => setState(() {
            if (!classIds.remove(id)) classIds.add(id);
          }),
          people: [_p('1', 'مينا فادي')],
          onRemovePerson: (_) {},
          onPickPeople: () {},
        ),
      );
}

Future<void> _choose(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label));
  await t.pumpAndSettle();
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

Announcement _announcement() => Announcement(
      id: 'a',
      title: 'اجتماع الخدام يوم الجمعة',
      body: 'نتقابل الساعة سبعة في قاعة الكنيسة.',
      audience: AnnouncementAudience.boys,
      includeGeneral: true,
      classNames: const [],
      createdAt: DateTime.now(),
      recipients: 2,
      readCount: 1,
      senderName: 'أبانوب',
    );

void main() {
  group('choosing who gets it', () {
    testWidgets('only the chosen row opens its own control', (t) async {
      await _pump(t, const _Selector());
      for (final a in AnnouncementAudience.values) {
        expect(find.text(a.label), findsOneWidget);
      }
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(ClassFilterGrid), findsNothing);
      expect(find.text(AppStrings.pickPeople), findsNothing);

      await _choose(t, AppStrings.audienceClasses);
      // Nothing ticked means nothing here, so there is no «الكل».
      expect(find.text(AppStrings.all), findsNothing);
      await _choose(t, '3 بنات');
      expect(t.state<_SelectorState>(find.byType(_Selector)).classIds, {'g3'});

      await _choose(t, AppStrings.audiencePeople);
      expect(find.byType(ClassFilterGrid), findsNothing);
      expect(find.text('مينا فادي'), findsOneWidget);
      expect(find.text(AppStrings.pickPeople), findsOneWidget);
    });

    testWidgets('boys and girls offer the general servants, off at first',
        (t) async {
      await _pump(t, const _Selector());
      for (final label in [
        AppStrings.audienceBoys,
        AppStrings.audienceGirls,
      ]) {
        await _choose(t, label);
        expect(find.byType(SwitchListTile), findsOneWidget);
      }
      SwitchListTile tile() => t.widget(find.byType(SwitchListTile));
      expect(tile().value, isFalse);
      await _choose(t, AppStrings.includeGeneral);
      expect(tile().value, isTrue);
    });

    testWidgets('fits a narrow phone with large text', (t) async {
      await _pump(t, const _Selector(), textScale: 2);
      for (final a in AnnouncementAudience.values) {
        await _choose(t, a.label);
        expect(t.takeException(), isNull, reason: a.value);
      }
    });
  });

  group('picking by name', () {
    final servants = [
      _p('1', 'أندرو'),
      _p('2', 'بيشوي', role: 'general_servant'),
      _p('3', 'مارينا'),
    ];

    Widget sheet({Set<String> selected = const {}}) =>
        ServantPickerSheet(servants: servants, selected: selected);

    List<bool?> ticks(WidgetTester t) => [
          for (final w
              in t.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)))
            w.value,
        ];

    testWidgets('those already chosen come first', (t) async {
      await _pump(t, sheet(selected: {'3'}));
      expect(t.getTopLeft(find.text('مارينا')).dy,
          lessThan(t.getTopLeft(find.text('أندرو')).dy));
      // Ticking does not move rows.
      final before = t.getTopLeft(find.text('أندرو'));
      await t.tap(find.text('أندرو'));
      await t.pump();
      expect(t.getTopLeft(find.text('أندرو')), before);
    });

    testWidgets('by role, all of those shown, and clear', (t) async {
      await _pump(t, sheet());
      await t.tap(
          find.widgetWithText(ChoiceChip, AppStrings.audienceGeneral));
      await t.pumpAndSettle();
      expect(find.byType(CheckboxListTile), findsOneWidget);
      await t.tap(find.text(AppStrings.pickerSelectAll));
      await t.pump();

      await t.tap(find.widgetWithText(ChoiceChip, AppStrings.pickerAll));
      await t.pumpAndSettle();
      expect(ticks(t).where((v) => v == true), hasLength(1));
      expect(find.textContaining(AppStrings.peopleChosen(1)), findsOneWidget);

      await t.tap(find.text(AppStrings.pickerClear));
      await t.pump();
      expect(ticks(t), everyElement(isFalse));
    });

    testWidgets('fits a narrow phone with large text', (t) async {
      await _pump(t, sheet(), textScale: 1.6);
      expect(t.takeException(), isNull);
    });
  });

  group('the sent list', () {
    testWidgets('says who, by whom and how far read', (t) async {
      await _pump(
        t,
        ListView(children: [
          AnnouncementCard(
              announcement: _announcement(), onTap: () {}, onDelete: () {}),
        ]),
        textScale: 1.6,
      );
      expect(
          find.text(AppStrings.withGeneral(AppStrings.audienceBoys)),
          findsOneWidget);
      expect(find.textContaining('أبانوب'), findsOneWidget);
      expect(find.text(AppStrings.readOf(1, 2)), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('deletes from its menu, not by tapping the card', (t) async {
      var opened = 0;
      var deleted = 0;
      await _pump(
        t,
        ListView(children: [
          AnnouncementCard(
            announcement: _announcement(),
            onTap: () => opened++,
            onDelete: () => deleted++,
          ),
        ]),
      );
      expect(find.text(AppStrings.deleteAnnouncement), findsNothing);
      await t.tap(find.byType(PopupMenuButton<bool>));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.deleteAnnouncement));
      await t.pumpAndSettle();
      expect((opened, deleted), (0, 1));
      await t.tap(find.text('اجتماع الخدام يوم الجمعة'));
      expect(opened, 1);
    });
  });

  group('who read it', () {
    Future<bool?> Function() open(
      WidgetTester t,
      List<AnnouncementRead> reads,
    ) {
      bool? result;
      return () async {
        await _pump(
          t,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<bool>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AnnouncementReadsSheet(
                    announcement: _announcement(),
                    load: () async => reads,
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        return result;
      };
    }

    testWidgets('unread first, read in their own tab', (t) async {
      await open(t, [
        const AnnouncementRead(
            userId: '1', fullName: 'كيرلس', mobile: '01000000000'),
        AnnouncementRead(
            userId: '2', fullName: 'مارينا', readAt: DateTime.now()),
      ])();
      expect(find.text('${AppStrings.unreadTab} (1)'), findsOneWidget);
      expect(find.text('كيرلس'), findsOneWidget);
      expect(find.byTooltip(AppStrings.remindOnWhatsApp), findsOneWidget);
      expect(find.text('مارينا'), findsNothing);

      await t.tap(find.text('${AppStrings.readTab} (1)'));
      await t.pumpAndSettle();
      expect(find.text('مارينا'), findsOneWidget);
      expect(find.text('كيرلس'), findsNothing);
      expect(find.byTooltip(AppStrings.remindOnWhatsApp), findsNothing);
    });

    testWidgets('says so when everyone has read it', (t) async {
      await open(t, [
        AnnouncementRead(
            userId: '2', fullName: 'مارينا', readAt: DateTime.now()),
      ])();
      expect(find.text(AppStrings.everyoneRead), findsOneWidget);
    });

    testWidgets('delete closes the sheet and asks for it', (t) async {
      bool? result;
      await _pump(
        t,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (_) => AnnouncementReadsSheet(
                  announcement: _announcement(),
                  load: () async => const [],
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.byType(PopupMenuButton<bool>));
      await t.pumpAndSettle();
      await t.tap(find.text(AppStrings.deleteAnnouncement));
      await t.pumpAndSettle();
      expect(result, isTrue);
      expect(find.byType(AnnouncementReadsSheet), findsNothing);
    });
  });
}
