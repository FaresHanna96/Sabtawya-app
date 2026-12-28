// أمين الخدمة switches the extra rights on from the servant's data screen.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/repositories/class_repository.dart';
import 'package:sabtawya/data/repositories/servant_repository.dart';
import 'package:sabtawya/features/servants/servant_data_screen.dart';
import 'package:sabtawya/features/servants/servant_permissions_card.dart';
import 'package:sabtawya/features/servants/servants_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'support/keyboard.dart';

const _view = ServantPermission.viewAllClasses;
const _events = ServantPermission.eventsAll;

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream<AuthState>.empty();
}

class _Admin extends SessionController {
  _Admin() : super(auth: const _NoAuth());
  @override
  bool get isAdmin => true;
}

Profile _person({
  String id = 's1',
  String name = 'مينا عماد فؤاد',
  AppRole role = AppRole.servant,
  Set<ServantPermission> permissions = const {},
}) =>
    Profile(
      id: id,
      fullName: name,
      role: role,
      isActive: true,
      mobile: '01000000000',
      birthDate: DateTime(1990, 1, 1),
      permissions: permissions,
    );

class _Servants extends ServantRepository {
  _Servants([this.people = const [], this.facts = const {}]);

  final List<Profile> people;
  final Map<String, ServantDetails> facts;

  /// What the sheet wrote, and what the edit page saved.
  final saved = <Set<ServantPermission>>[];
  int details_ = 0;

  @override
  Future<List<Profile>> servants({bool includeInactive = true}) async => people;
  @override
  Future<List<ServantInvite>> pendingInvites() async => const [];
  @override
  Future<Map<String, ServantDetails>> details() async => facts;

  @override
  Future<void> savePermissions(
    String servantId,
    Set<ServantPermission> permissions,
  ) async =>
      saved.add(permissions);

  @override
  Future<void> saveDetails({
    required String servantId,
    required String fullName,
    String? mobile,
    DateTime? birthDate,
    String? address,
    String? confessor,
    String? occupation,
    AppRole? role,
  }) async =>
      details_++;
}

class _Classes extends ClassRepository {
  const _Classes();
  @override
  Future<List<SchoolClass>> list({bool includeInactive = false}) async =>
      const [
        SchoolClass(id: 'c1', name: 'فصل ١', sortOrder: 1, isActive: true)
      ];
  @override
  Future<List<ClassServant>> allAssignments() async => const [];
}

Future<void> _show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(800, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<SessionController>(
      create: (_) => _Admin(),
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

Future<_Servants> _list(WidgetTester tester, List<Profile> people) async {
  final repository = _Servants(people);
  await _show(
    tester,
    ServantsScreen(
      repository: repository,
      classRepository: const _Classes(),
    ),
  );
  return repository;
}

/// The list, then the permissions of its one servant.
Future<_Servants> _openSheet(WidgetTester tester, Profile servant) async {
  final repository = await _list(tester, [servant]);
  await _tap(tester, find.byKey(ValueKey('permissions-${servant.id}')));
  return repository;
}

SwitchListTile _switch(WidgetTester tester, ServantPermission p) =>
    tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, p.label));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _flip(ServantPermission p) =>
    find.widgetWithText(SwitchListTile, p.label);

final _save = find.widgetWithText(FilledButton, AppStrings.save);

void main() {
  testWidgets('the edit page no longer holds the permissions', (tester) async {
    await _show(
      tester,
      ServantDataScreen(
        servant: _person(),
        details: null,
        classes: await const _Classes().list(),
        assignment: null,
        repository: _Servants(),
        classRepository: const _Classes(),
      ),
    );
    expect(find.text('صلاحيات إضافية'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('a searched servant shows above the keyboard', (tester) async {
    await _list(tester, [
      for (var i = 0; i < 12; i++) _person(id: 's$i', name: 'خادم $i'),
      _person(id: 'z', name: 'كيرلس'),
    ]);
    await expectNameAboveKeyboard(tester,
        box: find.byType(TextField),
        text: 'كيرلس',
        name: find
            .descendant(of: find.byType(ListView), matching: find.text('كيرلس'))
            .last);
  });

  testWidgets('the mobile number starts beside its icon, like the other lines',
      (tester) async {
    await _show(
      tester,
      Directionality(
        textDirection: TextDirection.rtl,
        child: ServantsScreen(
          repository: _Servants(
            [_person()],
            const {
              's1': ServantDetails(
                profileId: 's1',
                occupation: 'مهندس',
                confessor: 'أبونا بولس',
              ),
            },
          ),
          classRepository: const _Classes(),
        ),
      ),
    );
    // Where the letters themselves start, not the box around them.
    double start(String text) {
      final line = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      );
      final right = line
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: text.length),
          )
          .map((b) => b.right)
          .reduce((a, b) => a > b ? a : b);
      return line.localToGlobal(Offset(right, 0)).dx;
    }

    expect(start('01000000000'), closeTo(start('مهندس'), 1));
    expect(start('01000000000'), closeTo(start('أبونا بولس'), 1));
  });

  testWidgets('only an active خادم has the button', (tester) async {
    await _list(tester, [
      _person(),
      _person(id: 'a', name: 'أمين', role: AppRole.admin),
      _person(id: 'g', name: 'عام', role: AppRole.generalServant),
      const Profile(
          id: 'off', fullName: 'موقوف', role: AppRole.servant, isActive: false),
    ]);
    expect(find.byKey(const ValueKey('permissions-s1')), findsOneWidget);
    for (final id in ['a', 'g', 'off']) {
      expect(find.byKey(ValueKey('permissions-$id')), findsNothing);
    }
  });

  testWidgets('the button says how many are on', (tester) async {
    await _list(tester, [
      _person(permissions: {_view, _events}),
    ]);
    expect(find.text(AppStrings.permissionsButton(2)), findsOneWidget);
  });

  testWidgets('every switch is offered', (tester) async {
    await _openSheet(tester, _person());
    expect(find.byType(SwitchListTile),
        findsNWidgets(ServantPermission.values.length));
  });

  testWidgets('trips switch «كل الفصول» on, and saving sends both',
      (tester) async {
    final repository = await _openSheet(tester, _person());
    await _tap(tester, _flip(_events));
    expect(_switch(tester, _view).value, isTrue);
    await _tap(tester, _save);
    expect(repository.saved, [
      {_view, _events}
    ]);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('turning «كل الفصول» off clears what needs it', (tester) async {
    final repository =
        await _openSheet(tester, _person(permissions: {_view, _events}));
    await _tap(tester, _flip(_view));
    expect(_switch(tester, _events).value, isFalse);
    await _tap(tester, _save);
    expect(repository.saved, [<ServantPermission>{}]);
  });

  testWidgets('nothing changed, nothing to save', (tester) async {
    final repository = await _openSheet(tester, _person(permissions: {_view}));
    expect(tester.widget<FilledButton>(_save).onPressed, isNull);
    expect(repository.saved, isEmpty);
  });

  testWidgets('the card counts, explains and clears', (tester) async {
    await _openSheet(tester, _person());
    final total = ServantPermission.values.length;
    expect(find.text(AppStrings.permissionsCount(0, total)), findsOneWidget);
    expect(find.text(AppStrings.permissionsClear), findsNothing);
    // Each switch that needs «كل الفصول» says so while it is off.
    expect(find.text(AppStrings.permissionOpensViewAll), findsNWidgets(5));

    await _tap(tester, _flip(_events));
    expect(find.text(AppStrings.permissionsCount(2, total)), findsOneWidget);
    expect(find.text(AppStrings.permissionOpensViewAll), findsNothing);

    await _tap(tester, find.text(AppStrings.permissionsClear));
    expect(find.text(AppStrings.permissionsCount(0, total)), findsOneWidget);
  });

  testWidgets('the card fits a narrow phone at large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(320, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SingleChildScrollView(
            child: ServantPermissionsCard(
              selected: const {_view, _events},
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
