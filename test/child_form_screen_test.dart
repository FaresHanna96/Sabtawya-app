// The add / edit child form: essentials first for a new child, phones
// checked as Egyptian mobiles (old stored numbers left alone), required fields
// marked, notes in a card of their own, and a hint when a child like the one
// being typed is registered already.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/repositories/child_repository.dart';
import 'package:sabtawya/data/repositories/class_repository.dart';
import 'package:sabtawya/features/children/child_form_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

class _Classes extends ClassRepository {
  const _Classes();
  @override
  Future<List<SchoolClass>> list({bool includeInactive = false}) async => const [
        SchoolClass(id: 'c1', name: 'خامسة بنين', sortOrder: 1, isActive: true),
      ];
}

class _Children extends ChildRepository {
  _Children({this.matches = const <SimilarChild>[]});

  final List<SimilarChild> matches;
  final asked = <String>[];
  Child? saved;

  @override
  Future<Map<String, List<SimilarChild>>> similar(
    List<SimilarQuery> queries,
  ) async {
    asked.add(queries.single.name);
    return {'': matches};
  }

  @override
  Future<Child> update(Child child) async => saved = child;

  @override
  Future<Child> create(Child child) async => saved = child;
}

const _mina = SimilarChild(
  key: '',
  childId: 'k9',
  fullName: 'مينا عادل',
  classId: 'c1',
  className: 'خامسة بنين',
  isActive: true,
  reason: 'same_name',
);

const _existing = Child(
  id: 'k1',
  classId: 'c1',
  fullName: 'بيشوي سمير',
  gender: Gender.boy,
  isActive: true,
  mobile: '0221234567', // an old landline, from before the check
  motherMobile: '01012345678',
  school: 'مدرسة النصر',
  notes: 'بيحب الترانيم',
);

Future<_Children> _open(
  WidgetTester tester, {
  Child? child,
  List<SimilarChild> matches = const <SimilarChild>[],
}) async {
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final children = _Children(matches: matches);
  await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
    value: _Admin(),
    child: MaterialApp(
      theme: AppTheme.light(),
      builder: (context, app) =>
          Directionality(textDirection: TextDirection.rtl, child: app!),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => ChildFormScreen(
                  child: child,
                  childRepository: children,
                  classRepository: const _Classes(),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return children;
}

Finder _fieldLabelled(String label) => find.ancestor(
      of: find.textContaining(label),
      matching: find.byType(TextFormField),
    );

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text(AppStrings.save));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new child shows the essentials, the rest opens on request',
      (tester) async {
    await _open(tester);

    expect(find.text(AppStrings.personalInfo), findsOneWidget);
    expect(find.text(AppStrings.extraInfo), findsOneWidget);
    expect(find.text(AppStrings.parentsInfo), findsNothing);
    expect(find.text(AppStrings.homeInfo), findsNothing);

    await tester.tap(find.text(AppStrings.extraInfo));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.parentsInfo), findsOneWidget);
    expect(find.text(AppStrings.churchInfo), findsOneWidget);
    expect(find.byIcon(Icons.school_rounded), findsOneWidget);
    expect(find.text(AppStrings.homeInfo), findsOneWidget);
  });

  testWidgets('editing shows every section, notes in a card of its own',
      (tester) async {
    await _open(tester, child: _existing);

    expect(find.text(AppStrings.extraInfo), findsNothing);
    expect(find.text(AppStrings.parentsInfo), findsOneWidget);
    expect(find.text(AppStrings.homeInfo), findsOneWidget);
    // School holds only the school now; the notes have their own card.
    final school = find
        .ancestor(
          of: find.byIcon(Icons.school_rounded),
          matching: find.byType(Material),
        )
        .first;
    expect(
      find.descendant(of: school, matching: find.text('مدرسة النصر')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: school, matching: find.text('بيحب الترانيم')),
      findsNothing,
    );
    final notes = find
        .ancestor(
          of: find.byIcon(Icons.notes_rounded),
          matching: find.byType(Material),
        )
        .first;
    expect(
      find.descendant(of: notes, matching: find.text('بيحب الترانيم')),
      findsOneWidget,
    );
  });

  testWidgets('class and name are marked as required', (tester) async {
    await _open(tester);
    expect(find.textContaining(' *', findRichText: true), findsNWidgets(2));
  });

  testWidgets('a wrong phone in a folded section opens it and says why',
      (tester) async {
    final repo = await _open(tester);
    await tester.enterText(_fieldLabelled(AppStrings.childName), 'مينا');
    await tester.tap(find.text(AppStrings.extraInfo));
    await tester.pumpAndSettle();
    await tester.enterText(_fieldLabelled(AppStrings.motherMobile), '0123');
    // Fold it again, then save.
    await tester.tap(find.text(AppStrings.extraInfo));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.parentsInfo), findsNothing);

    await _save(tester);
    expect(find.text(AppStrings.parentsInfo), findsOneWidget);
    expect(find.text(AppStrings.mobileEgyptInvalid), findsOneWidget);
    expect(repo.saved, isNull);
  });

  testWidgets('an Egyptian mobile saves', (tester) async {
    final repo = await _open(tester);
    await tester.enterText(_fieldLabelled(AppStrings.childName), 'مينا');
    await tester.enterText(_fieldLabelled(AppStrings.childMobile), '01012345678');
    await _save(tester);
    expect(find.text(AppStrings.mobileEgyptInvalid), findsNothing);
    expect(repo.saved?.mobile, '01012345678');
  });

  testWidgets('an old stored number does not block saving, a new wrong one does',
      (tester) async {
    final repo = await _open(tester, child: _existing);
    await _save(tester);
    expect(find.text(AppStrings.mobileEgyptInvalid), findsNothing);
    expect(repo.saved?.mobile, '0221234567');
  });

  testWidgets('a changed number must be an Egyptian mobile', (tester) async {
    final repo = await _open(tester, child: _existing);
    await tester.enterText(_fieldLabelled(AppStrings.childMobile), '0221234568');
    await _save(tester);
    expect(find.text(AppStrings.mobileEgyptInvalid), findsOneWidget);
    expect(repo.saved, isNull);
  });

  testWidgets('a child like this one is pointed out once the name is left',
      (tester) async {
    final repo = await _open(tester, matches: const [_mina]);
    await tester.enterText(_fieldLabelled(AppStrings.childName), 'مينا عادل');
    await tester.pump();
    expect(repo.asked, isEmpty);

    // Leave the name.
    await tester.tap(find.textContaining(AppStrings.childMobile).first);
    await tester.pumpAndSettle();
    expect(repo.asked, ['مينا عادل']);
    expect(
      find.text(AppStrings.similarChildHint('مينا عادل', 'خامسة بنين')),
      findsOneWidget,
    );
    expect(find.text(AppStrings.similarChildOpen), findsOneWidget);

    // Typing a different name drops the hint.
    await tester.enterText(_fieldLabelled(AppStrings.childName), 'بولا');
    await tester.pump();
    expect(
      find.text(AppStrings.similarChildHint('مينا عادل', 'خامسة بنين')),
      findsNothing,
    );
  });

  testWidgets('editing never looks for look-alikes on its own',
      (tester) async {
    final repo = await _open(tester, child: _existing);
    await tester.enterText(_fieldLabelled(AppStrings.childName), 'بيشوي');
    await tester.tap(find.textContaining(AppStrings.childMobile).first);
    await tester.pumpAndSettle();
    expect(repo.asked, isEmpty);
  });
}
