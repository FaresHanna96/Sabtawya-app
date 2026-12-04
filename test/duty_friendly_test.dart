import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/duty.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/repositories/duty_repository.dart';
import 'package:sabtawya/features/duty/duty_roles_screen.dart';
import 'package:sabtawya/features/duty/duty_screen.dart';

final _day = DutyDay(date: DateTime(2026, 12, 5), jobs: const [
  DutyJob(roleId: 'r1', role: 'الباب', servantId: 'a', servant: 'مارك'),
  DutyJob(roleId: 'r2', role: 'المنبر'),
  DutyJob(roleId: 'r3', role: 'صلاة'),
]);

class _Repo extends DutyRepository {
  _Repo({this.failSave = false});
  final bool failSave;
  final calls = <String>[];

  @override
  Future<void> saveRole({
    String? id,
    required String name,
    String? classId,
    required List<String> servantIds,
  }) async {
    if (failSave) throw StateError('no');
    calls.add('save');
  }

  @override
  Future<void> fill({int weeks = 8}) async => calls.add('fill $weeks');
}

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: child),
        ),
      ),
    );

void main() {
  testWidgets('the admin sees what is empty and taps to assign', (tester) async {
    DutyJob? assigned;
    await _pump(
      tester,
      DutyBoardView(days: [_day], onAssign: (job) => assigned = job),
    );
    expect(find.text(AppStrings.dutyUnassigned(2)), findsOneWidget);
    expect(find.text(AppStrings.dutyPickServants), findsNWidgets(2));
    await tester.tap(find.text('المنبر'));
    expect(assigned?.roleId, 'r2');
  });

  testWidgets('the admin opens jobs and servants from inside the page',
      (tester) async {
    var opened = false;
    await _pump(
        tester, DutyBoardView(days: [_day], onManage: () => opened = true));
    await tester.tap(find.text(AppStrings.dutyManage));
    expect(opened, isTrue);
  });

  testWidgets('a servant gets no guide and no assign prompt', (tester) async {
    await _pump(tester, DutyBoardView(days: [_day]));
    expect(find.text(AppStrings.dutyUnassigned(2)), findsNothing);
    expect(find.text(AppStrings.dutyPickServants), findsNothing);
    expect(find.text(AppStrings.dutyManage), findsNothing);
    expect(find.text(AppStrings.dutyNobody), findsNWidgets(2));
  });

  testWidgets('several servants are picked at once, with search',
      (tester) async {
    List<String>? picked;
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked = await showModalBottomSheet<List<String>>(
            context: context,
            isScrollControlled: true,
            builder: (_) => const DutyServantPicker(servants: [
              Profile(id: 'a', fullName: 'مارك', role: AppRole.servant, isActive: true),
              Profile(id: 'b', fullName: 'ساندرا', role: AppRole.servant, isActive: true),
              Profile(id: 'c', fullName: 'أبانوب', role: AppRole.servant, isActive: true),
            ]),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ساندرا'));
    await tester.enterText(find.byType(TextField), 'ابانوب');
    await tester.pump();
    expect(find.text('مارك'), findsNothing);
    await tester.tap(find.text('أبانوب'));
    await tester.pump();
    await tester.tap(find.text(AppStrings.dutyAddPicked(2)));
    await tester.pumpAndSettle();
    expect(picked, ['b', 'c']);
  });

  test('saving a job fills this Saturday only', () async {
    final repo = _Repo();
    await saveDutyRole(repo, name: 'الباب', servantIds: ['a']);
    expect(repo.calls, ['save', 'fill 1']);
  });

  test('a failed save does not fill', () async {
    final repo = _Repo(failSave: true);
    await expectLater(
        saveDutyRole(repo, name: 'الباب', servantIds: []), throwsStateError);
    expect(repo.calls, isEmpty);
  });
}
