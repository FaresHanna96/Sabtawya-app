// Excel import: a child being added, or renamed, needs a three-part name. A
// row that keeps a stored short name still updates the other columns.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/repositories/child_repository.dart';
import 'package:sabtawya/data/services/child_import_service.dart';
import 'package:sabtawya/data/services/excel_service.dart';

const _stored = Child(
  id: 'k1',
  classId: 'c1',
  fullName: 'مينا عادل',
  gender: Gender.boy,
  isActive: true,
  code: 'A1',
);

class _Children extends ChildRepository {
  const _Children();

  @override
  Future<List<Child>> byCodes(List<String> codes) async =>
      codes.contains('A1') ? const [_stored] : const [];

  @override
  Future<List<Child>> byClass(
    String classId, {
    bool includeInactive = false,
  }) async =>
      const [_stored];

  @override
  Future<Map<String, List<SimilarChild>>> similar(
    List<SimilarQuery> queries,
  ) async =>
      const {};
}

Future<ImportPlan> _resolve(
  List<ImportRow> rows, [
  ImportMode mode = ImportMode.addAndUpdate,
]) =>
    const ChildImportService(children: _Children())
        .resolve(rows: rows, classId: 'c1', mode: mode);

ImportRow _row(
  String name, {
  int number = 2,
  String? code,
  Gender gender = Gender.boy,
}) =>
    ImportRow(rowNumber: number, name: name, code: code, gender: gender);

void main() {
  test('a new child with a short name is reported and left out', () async {
    final plan = await _resolve([
      _row('بيشوي سمير'),
      _row('بيشوي سمير حنا', number: 3),
    ]);

    expect(plan.rows.first.errors, [AppStrings.nameThreeParts]);
    expect(plan.inserts.map((r) => r.name), ['بيشوي سمير حنا']);
    expect(plan.errorCount, 1);
  });

  test('a compound name counts as one part', () async {
    final plan = await _resolve([_row('بيشوي عبد المسيح')]);
    expect(plan.insertCount, 0);
    expect(plan.errorCount, 1);
  });

  test('a girl called ماري keeps her first name', () async {
    final plan =
        await _resolve([_row('ماري جرجس حنا', gender: Gender.girl)]);
    expect(plan.errorCount, 0);
    expect(plan.insertCount, 1);
  });

  test('an update keeping a stored short name passes', () async {
    final plan = await _resolve([_row('مينا  عادل')]);
    expect(plan.errorCount, 0);
    expect(plan.updateCount, 1);
  });

  test('an update changing to another short name is refused', () async {
    final plan = await _resolve([_row('مينا عماد', code: 'A1')]);
    expect(plan.updateCount, 0);
    expect(plan.rows.single.errors, [AppStrings.nameThreeParts]);
  });

  test('an update completing the name passes', () async {
    final plan = await _resolve([_row('مينا عادل فهمي', code: 'A1')]);
    expect(plan.errorCount, 0);
    expect(plan.updateCount, 1);
  });

  test('a skipped row is not complained about', () async {
    final plan = await _resolve(
      [_row('مينا عادل')],
      ImportMode.addNew,
    );
    expect(plan.errorCount, 0);
    expect(plan.skipCount, 1);
  });

  test('resolving again does not repeat the message', () async {
    final rows = [_row('بيشوي سمير')];
    await _resolve(rows);
    await _resolve(rows);
    expect(rows.single.errors, [AppStrings.nameThreeParts]);
  });
}
