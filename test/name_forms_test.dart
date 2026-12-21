// Every screen that takes a person's name refuses one shorter than ثلاثي, and
// a new servant cannot be saved without a birth date and a mobile number.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/repositories/child_repository.dart';
import 'package:sabtawya/data/repositories/class_repository.dart';
import 'package:sabtawya/data/repositories/servant_repository.dart';
import 'package:sabtawya/features/auth/signup_screen.dart';
import 'package:sabtawya/features/children/child_form_screen.dart';
import 'package:sabtawya/features/profile/my_profile_screen.dart';
import 'package:sabtawya/features/servants/servant_data_screen.dart';
import 'package:sabtawya/features/servants/servant_invite_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _short = 'مينا عادل';
const _full = 'مينا عادل فهمي';

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

class _Session extends SessionController {
  _Session({this.me}) : super(auth: const _NoAuth());

  final Profile? me;
  final signedUp = <String>[];

  @override
  Profile? get profile => me;
  @override
  bool get isAdmin => true;
  @override
  Future<void> refreshAll() async {}
  @override
  Future<void> refreshClasses() async {}

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    required AppRole role,
    Gender? gender,
    String? mobile,
    DateTime? birthDate,
    String? address,
    String? confessor,
    String? occupation,
  }) async {
    signedUp.add(fullName);
    return false;
  }
}

class _Servants extends ServantRepository {
  _Servants();

  final saved = <String>[];
  final invited = <String>[];

  @override
  Future<ServantDetails?> myDetails() async => null;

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
      saved.add(fullName);

  @override
  Future<void> createInvite({
    required String email,
    required String fullName,
    required AppRole role,
    String? mobile,
    DateTime? birthDate,
    String? address,
    String? confessor,
    String? occupation,
    List<String> classIds = const <String>[],
  }) async =>
      invited.add(fullName);
}

class _Classes extends ClassRepository {
  const _Classes();
  @override
  Future<List<SchoolClass>> list({bool includeInactive = false}) async => [
        for (var i = 1; i <= 8; i++)
          SchoolClass(id: 'c$i', name: 'فصل $i', sortOrder: i, isActive: true),
      ];
}

class _Children extends ChildRepository {
  _Children();

  Child? saved;

  @override
  Future<Map<String, List<SimilarChild>>> similar(
    List<SimilarQuery> queries,
  ) async =>
      const {};

  @override
  Future<Child> create(Child child) async => saved = child;

  @override
  Future<Child> update(Child child) async => saved = child;
}

/// A servant saved before the rules: two names, no birth date.
const _oldServant = Profile(
  id: 's1',
  fullName: _short,
  role: AppRole.servant,
  isActive: true,
);

const _withMobile = Profile(
  id: 's2',
  fullName: _full,
  role: AppRole.servant,
  isActive: true,
  mobile: '01012345678',
);

Future<void> _open(
  WidgetTester tester,
  Widget screen, {
  _Session? session,
  Size size = const Size(800, 3600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
    value: session ?? _Session(),
    child: MaterialApp(
      theme: AppTheme.light(),
      builder: (context, app) =>
          Directionality(textDirection: TextDirection.rtl, child: app!),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(builder: (_) => screen),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await _settle(tester);
}

/// Some screens animate for ever (the sign-up logo), so settle with a bounded
/// number of frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _field(String label) => find.ancestor(
      of: find.textContaining(label, findRichText: true),
      matching: find.byType(TextFormField),
    );

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(_field(label).first, text);
  await tester.pump();
}

/// Presses the button labelled [label], scrolling to it first.
Future<void> _press(WidgetTester tester, String label) async {
  final button = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(button);
  await _settle(tester);
  await tester.tap(button);
  await _settle(tester);
}

void main() {
  group('sign-up', () {
    Future<void> fill(WidgetTester tester, String name) async {
      await _type(tester, AppStrings.fullName, name);
      await _type(tester, AppStrings.email, 'a@example.com');
      await _type(tester, AppStrings.password, 'test-only-1');
      await _type(tester, AppStrings.confirmPassword, 'test-only-1');
    }

    Future<void> fillMobile(WidgetTester tester) =>
        _type(tester, AppStrings.mobile, '01012345678');

    Future<void> pickBirthDate(WidgetTester tester) async {
      await tester.ensureVisible(find.text(AppStrings.pickBirthDate));
      await tester.tap(find.text(AppStrings.pickBirthDate));
      await _settle(tester);
      // The picker asks the year, then the month, then the day.
      await tester
          .tap(find.byKey(ValueKey('birth-year-${DateTime.now().year - 25}')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('birth-month-1')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('birth-day-1')));
      await _settle(tester);
    }

    testWidgets('a two-part name, no birth date and no mobile are refused',
        (tester) async {
      final session = _Session();
      await _open(tester, const SignUpScreen(), session: session);
      await fill(tester, _short);
      await _press(tester, AppStrings.signUp);

      expect(find.text(AppStrings.nameThreeParts), findsOneWidget);
      expect(find.text(AppStrings.birthDateRequired), findsOneWidget);
      expect(find.text(AppStrings.servantMobileRequired), findsOneWidget);
      expect(session.signedUp, isEmpty);
    });

    testWidgets('three names, a birth date and a mobile sign up',
        (tester) async {
      final session = _Session();
      await _open(tester, const SignUpScreen(), session: session);
      await fill(tester, _full);
      await fillMobile(tester);
      await pickBirthDate(tester);
      await _press(tester, AppStrings.signUp);

      expect(find.text(AppStrings.birthDateRequired), findsNothing);
      expect(session.signedUp, [_full]);
    });
  });

  group('servant invite', () {
    Future<_Servants> open(WidgetTester tester, {Size? size}) async {
      final servants = _Servants();
      await _open(
        tester,
        ServantInviteScreen(
          repository: servants,
          classRepository: const _Classes(),
        ),
        size: size ?? const Size(800, 3600),
      );
      return servants;
    }

    testWidgets('a short name, no birth date and no mobile are refused',
        (tester) async {
      final servants = await open(tester);
      await _type(tester, AppStrings.servantName, _short);
      await _type(tester, AppStrings.email, 'a@example.com');
      await _press(tester, AppStrings.save);

      expect(find.text(AppStrings.nameThreeParts), findsOneWidget);
      expect(find.text(AppStrings.birthDateRequired), findsOneWidget);
      expect(find.text(AppStrings.servantMobileRequired), findsOneWidget);
      expect(servants.invited, isEmpty);
    });

    testWidgets('on a phone, a name scrolled out of view is still checked',
        (tester) async {
      final servants = await open(tester, size: const Size(360, 560));
      await _type(tester, AppStrings.servantName, _short);
      await _type(tester, AppStrings.email, 'a@example.com');
      FocusManager.instance.primaryFocus?.unfocus();
      await _press(tester, AppStrings.save);

      expect(servants.invited, isEmpty);
      // And the page goes back up to say why.
      expect(
          find.text(AppStrings.nameThreeParts).hitTestable(), findsOneWidget);
    });
  });

  group("the secretary's servant data", () {
    Future<_Servants> open(
      WidgetTester tester, {
      Size? size,
      Profile servant = _oldServant,
    }) async {
      final servants = _Servants();
      await _open(
        tester,
        ServantDataScreen(
          servant: servant,
          details: null,
          classes: await const _Classes().list(),
          assignment: null,
          repository: servants,
          classRepository: const _Classes(),
        ),
        size: size ?? const Size(800, 3600),
      );
      return servants;
    }

    testWidgets('an old servant with gaps does not block saving',
        (tester) async {
      final servants = await open(tester);
      await _press(tester, AppStrings.save);
      expect(servants.saved, [_short]);
    });

    testWidgets('a stored mobile cannot be removed', (tester) async {
      final servants = await open(tester, servant: _withMobile);
      await _type(tester, AppStrings.mobile, '');
      await _press(tester, AppStrings.save);
      expect(find.text(AppStrings.servantMobileRequired), findsOneWidget);
      expect(servants.saved, isEmpty);
    });

    testWidgets('a changed name must have three parts', (tester) async {
      final servants = await open(tester);
      await _type(tester, AppStrings.servantName, 'مينا عماد');
      await _press(tester, AppStrings.save);
      expect(find.text(AppStrings.nameThreeParts), findsOneWidget);
      expect(servants.saved, isEmpty);
    });

    testWidgets('on a phone, a changed name out of view is still checked',
        (tester) async {
      final servants = await open(tester, size: const Size(360, 560));
      await _type(tester, AppStrings.servantName, 'مينا عماد');
      FocusManager.instance.primaryFocus?.unfocus();
      await _press(tester, AppStrings.save);
      expect(servants.saved, isEmpty);
    });
  });

  group('my own data', () {
    Future<_Servants> open(
      WidgetTester tester, {
      Profile me = _oldServant,
    }) async {
      final servants = _Servants();
      await _open(
        tester,
        MyProfileScreen(repository: servants),
        session: _Session(me: me),
      );
      return servants;
    }

    testWidgets('left as stored, it saves', (tester) async {
      final servants = await open(tester);
      await _press(tester, AppStrings.save);
      expect(servants.saved, [_short]);
    });

    testWidgets('my stored mobile cannot be removed', (tester) async {
      final servants = await open(tester, me: _withMobile);
      await _type(tester, AppStrings.mobile, '');
      await _press(tester, AppStrings.save);
      expect(find.text(AppStrings.servantMobileRequired), findsOneWidget);
      expect(servants.saved, isEmpty);
    });

    testWidgets('a changed short name is refused, a full one saves',
        (tester) async {
      final servants = await open(tester);
      await _type(tester, AppStrings.servantName, 'مينا عبد المسيح');
      await _press(tester, AppStrings.save);
      expect(find.text(AppStrings.nameThreeParts), findsOneWidget);
      expect(servants.saved, isEmpty);

      await _type(tester, AppStrings.servantName, 'مينا عادل عبد المسيح');
      await _press(tester, AppStrings.save);
      expect(servants.saved, ['مينا عادل عبد المسيح']);
    });
  });

  group('the child form', () {
    const stored = Child(
      id: 'k1',
      classId: 'c1',
      fullName: _short,
      gender: Gender.boy,
      isActive: true,
    );

    Future<_Children> open(
      WidgetTester tester, {
      Child? child,
      Size? size,
    }) async {
      final children = _Children();
      await _open(
        tester,
        ChildFormScreen(
          child: child,
          childRepository: children,
          classRepository: const _Classes(),
        ),
        size: size ?? const Size(800, 3600),
      );
      return children;
    }

    testWidgets('a new child needs three names', (tester) async {
      final children = await open(tester);
      await _type(tester, AppStrings.childName, _short);
      await _press(tester, AppStrings.save);
      expect(find.text(AppStrings.nameThreeParts), findsOneWidget);
      expect(children.saved, isNull);

      await _type(tester, AppStrings.childName, _full);
      await _press(tester, AppStrings.save);
      expect(children.saved?.fullName, _full);
    });

    testWidgets('an old short name saves as it is', (tester) async {
      final children = await open(tester, child: stored);
      await _press(tester, AppStrings.save);
      expect(children.saved?.fullName, _short);
    });

    testWidgets('on a phone, a changed name out of view is still checked',
        (tester) async {
      final children =
          await open(tester, child: stored, size: const Size(360, 560));
      await _type(tester, AppStrings.childName, 'مينا عماد');
      FocusManager.instance.primaryFocus?.unfocus();
      // The notes sit at the far end of the form.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await _settle(tester);
      await _press(tester, AppStrings.save);

      expect(children.saved, isNull);
      expect(
          find.text(AppStrings.nameThreeParts).hitTestable(), findsOneWidget);
    });
  });
}
