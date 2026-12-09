// معارض الطايو: a fair's state on a given day, the list order, a child's row,
// and who may manage or record.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/tayio_fair.dart';

import 'support/permission_session.dart';

TayioFair _fair(String id, DateTime from, DateTime to, {DateTime? closedAt}) =>
    TayioFair(
      id: id,
      yearId: 'y',
      name: 'معرض $id',
      startsOn: from,
      endsOn: to,
      closedAt: closedAt,
    );

void main() {
  final from = DateTime(2026, 12, 1);
  final to = DateTime(2026, 12, 12);

  test('statusOn on the boundary days', () {
    final f = _fair('a', from, to);
    expect(f.statusOn(DateTime(2026, 11, 30)), FairStatus.upcoming);
    expect(f.statusOn(DateTime(2026, 12, 1)), FairStatus.open);
    expect(f.statusOn(DateTime(2026, 12, 12, 23, 59)), FairStatus.open);
    expect(f.statusOn(DateTime(2026, 12, 13)), FairStatus.finished);
  });

  test('closed early is finished', () {
    final f = _fair('a', from, to, closedAt: DateTime(2026, 12, 5));
    expect(f.statusOn(DateTime(2026, 12, 6)), FairStatus.finished);
  });

  test('daysLeft for 9 → 12 Dec is 3', () {
    expect(_fair('a', from, to).daysLeft(DateTime(2026, 12, 9, 18)), 3);
  });

  test('sortFairs: open, then upcoming, then finished, newest first', () {
    final today = DateTime(2026, 12, 9);
    final sorted = sortFairs([
      _fair('old', DateTime(2026, 9, 1), DateTime(2026, 9, 10)),
      _fair('next', DateTime(2027, 1, 1), DateTime(2027, 1, 5)),
      _fair('older', DateTime(2026, 8, 1), DateTime(2026, 8, 10)),
      _fair('now', from, to),
    ], today);
    expect(sorted.map((f) => f.id), ['now', 'next', 'old', 'older']);
  });

  test('TayioFair.fromMap reads the row', () {
    final f = TayioFair.fromMap({
      'id': 'f1',
      'year_id': 'y',
      'name': 'معرض عيد الميلاد',
      'starts_on': '2026-11-01',
      'ends_on': '2026-12-12',
      'closed_at': null,
    });
    expect(f.name, 'معرض عيد الميلاد');
    expect(f.startsOn, DateTime(2026, 11, 1));
    expect(f.closedAt, isNull);
  });

  test('FairChild keeps rangeEarned null for an earlier year', () {
    final c = FairChild.fromMap({
      'child_id': 'k',
      'child_name': 'مينا',
      'class_id': 'c1',
      'class_name': 'تانية أ',
      'range_earned': null,
      'available': 0,
      'spent_here': 30,
      'came': true,
    });
    expect(c.rangeEarned, isNull);
    expect(c.spentHere, 30);
    expect(c.came, isTrue);
  });

  test('a child came when they spent, whatever the server marks', () {
    FairChild child(int spent, bool came) =>
        FairChild.fromMap({'spent_here': spent, 'came': came});
    expect(child(5, true).came, isTrue);
    expect(child(0, true).came, isFalse);
  });

  test('Wallet reads the RPC row', () {
    final w = Wallet.fromMap({'earned': 60, 'spent': 30, 'available': 30});
    expect([w.earned, w.spent, w.available], [60, 30, 30]);
  });

  group('who manages and records', () {
    test('admin and general servant manage', () {
      expect(PermissionSession(role: AppRole.admin).canManageFairs, isTrue);
      expect(PermissionSession(role: AppRole.generalServant).canManageFairs,
          isTrue);
    });

    test('a servant manages only with the switch', () {
      expect(PermissionSession().canManageFairs, isFalse);
      expect(
        PermissionSession(permissions: {
          ServantPermission.viewAllClasses,
          ServantPermission.tayioFairs,
        }).canManageFairs,
        isTrue,
      );
    });

    test('a plain servant records for their class only', () {
      final s = PermissionSession(permissions: const {});
      expect(s.canRecordFair('c1'), isTrue);
      expect(s.canRecordFair('c2'), isFalse);
      expect(s.seesAllForFairs, isFalse);
    });

    test('a manager records for any class', () {
      final s = PermissionSession(permissions: {
        ServantPermission.viewAllClasses,
        ServantPermission.tayioFairs,
      });
      expect(s.canRecordFair('c2'), isTrue);
      expect(s.seesAllForFairs, isTrue);
    });

    test('the switch brings «كل الفصول» with it', () {
      expect(ServantPermission.tayioFairs.needsViewAll, isTrue);
      expect(ServantPermission.tayioFairs.wire, 'tayio_fairs');
    });
  });

  test('days left ignore the clock change', () {
    final fair = TayioFair(
      id: 'f',
      yearId: 'y',
      name: 'معرض',
      startsOn: DateTime(2027, 4, 20),
      endsOn: DateTime(2027, 5, 2),
    );
    expect(fair.daysLeft(DateTime(2027, 4, 29)), 3);
    expect(fair.daysToStart(DateTime(2027, 4, 10)), 10);
  });
}
