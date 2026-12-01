// صلاحيات إضافية: what the model reads and what the session lets a person do.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/attendance_repository.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/repositories/class_repository.dart';
import 'package:sabtawya/data/services/caller_id_service.dart';
import 'package:sabtawya/data/services/device_cleanup.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _view = ServantPermission.viewAllClasses;
const _att = ServantPermission.attendanceAll;
const _comp = ServantPermission.competitions;
const _events = ServantPermission.eventsAll;

class _Auth extends AuthRepository {
  _Auth(this.row);
  Map<String, dynamic> row;

  @override
  Stream<AuthState> get authChanges => const Stream.empty();
  @override
  Session? get currentSession => null;
  @override
  Future<Profile?> currentProfile() async => Profile.fromMap(row);
}

ClassOverview _class(String id) => ClassOverview.fromMap({
      'class_id': id,
      'class_name': id,
      'is_active': true,
    });

class _Classes extends ClassRepository {
  _Classes({this.served = const {'c1'}});
  final Set<String> served;
  int asked = 0;
  bool fails = false;

  @override
  Future<List<ClassOverview>> overview({bool includeInactive = false}) async =>
      [_class('c1'), _class('c2')];
  @override
  Future<Set<String>> servedClassIds(String servantId) async {
    asked++;
    if (fails) throw StateError('offline');
    return served;
  }
}

class _Years extends AttendanceRepository {
  const _Years();
  @override
  Future<AttendanceYear?> currentYear() async => null;
}

class _Cleanup extends DeviceCleanup {
  @override
  Future<void> hideNames() async {}
  @override
  Future<void> wipe() async {}
  @override
  Future<void> forgetPush({required bool server}) async {}
  @override
  Future<void> registerPush() async {}
}

Map<String, dynamic> _row({
  String role = 'servant',
  List<String> permissions = const [],
}) =>
    {
      'id': 'u1',
      'full_name': 'S',
      'role': role,
      'is_active': true,
      'permissions': permissions,
    };

Future<(SessionController, _Auth, _Classes)> _signedIn(
  Map<String, dynamic> row, {
  Set<String> served = const {'c1'},
}) async {
  final auth = _Auth(row);
  final classes = _Classes(served: served);
  final session = SessionController(
    auth: auth,
    classes: classes,
    attendance: const _Years(),
    cleanup: _Cleanup(),
  );
  addTearDown(session.dispose);
  await session.load();
  return (session, auth, classes);
}

List<String> _ids(List<ClassOverview> list) => [for (final c in list) c.classId];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the model', () {
    test('reads the switches and ignores ones it does not know', () {
      final p = Profile.fromMap(_row(permissions: ['view_all_classes', 'x']));
      expect(p.permissions, {_view});
      expect(Profile.fromMap({'id': 'u'}).permissions, isEmpty);
    });

    test('a switch turns on «كل الفصول» with it', () {
      expect(togglePermission({}, _events, true), {_view, _events});
    });

    test('turning «كل الفصول» off turns everything off', () {
      expect(togglePermission({_view, _att, _comp}, _view, false), isEmpty);
    });

    test('adding events needs no «كل الفصول»', () {
      const add = ServantPermission.eventsCreate;
      expect(togglePermission({}, add, true), {add});
      expect(togglePermission({_view, _att, add}, _view, false), {add});
    });

    test('turning another off leaves the rest', () {
      expect(togglePermission({_view, _att, _comp}, _att, false),
          {_view, _comp});
    });
  });

  group('the session', () {
    test('a permitted servant: own classes and visible classes', () async {
      final (s, _, _) =
          await _signedIn(_row(permissions: ['view_all_classes']));
      expect(_ids(s.myClasses), ['c1']);
      expect(_ids(s.visibleClasses), ['c1', 'c2']);
      expect(s.canViewAllClasses, isTrue);
      expect(s.canEditChildren('c1'), isTrue);
      expect(s.canEditChildren('c2'), isFalse);
      expect(s.canTakeAttendance('c1'), isTrue);
      expect(s.canTakeAttendance('c2'), isFalse);
      expect(s.canHandleEvents('c2'), isFalse);
      expect(s.canManageCompetitions, isFalse);
      expect(s.defaultClassFilter, {'c1'});
      expect(s.homeClassScope, {'c1'});
    });

    test('each switch opens its own thing', () async {
      final (s, _, _) = await _signedIn(_row(permissions: [
        'view_all_classes',
        'attendance_all',
        'competitions',
        'events_all',
      ]));
      expect(s.canTakeAttendance('c2'), isTrue);
      expect(s.canHandleEvents('c2'), isTrue);
      expect(s.canManageCompetitions, isTrue);
      expect(s.canEditChildren('c2'), isFalse);
    });

    test('a permitted servant with no class adds no children', () async {
      final (s, _, _) = await _signedIn(
        _row(permissions: ['view_all_classes']),
        served: {},
      );
      expect(s.myClasses, isEmpty);
      expect(_ids(s.visibleClasses), ['c1', 'c2']);
      expect(s.canAddChildren, isFalse);
    });

    test('a plain servant is as before', () async {
      final (s, _, classes) = await _signedIn(_row());
      expect(_ids(s.myClasses), ['c1', 'c2']);
      expect(s.visibleClasses, s.myClasses);
      expect(s.canViewAllClasses, isFalse);
      expect(s.canAddChildren, isTrue);
      expect(s.defaultClassFilter, isEmpty);
      expect(s.homeClassScope, isNull);
      expect(classes.asked, 0);
    });

    test('a general servant is as before', () async {
      final (s, _, classes) =
          await _signedIn(_row(role: 'general_servant'));
      expect(_ids(s.myClasses), ['c1', 'c2']);
      expect(s.canViewAllClasses, isTrue);
      expect(s.canTakeAttendance('c2'), isTrue);
      expect(s.canHandleEvents('c2'), isTrue);
      expect(s.canManageCompetitions, isTrue);
      expect(s.canEditChildren('c1'), isFalse);
      expect(s.canAddChildren, isFalse);
      expect(s.homeClassScope, isNull);
      expect(classes.asked, 0);
    });

    test('who may add an event', () async {
      final (plain, _, _) = await _signedIn(_row());
      expect(plain.canCreateEvents, isFalse);
      final (given, _, _) =
          await _signedIn(_row(permissions: ['events_create']));
      expect(given.canCreateEvents, isTrue);
      expect(given.canViewAllClasses, isFalse);
      final (general, _, _) =
          await _signedIn(_row(role: 'general_servant'));
      expect(general.canCreateEvents, isTrue);
      final (admin, _, _) = await _signedIn(_row(role: 'admin'));
      expect(admin.canCreateEvents, isTrue);
    });

    test('an admin may do everything', () async {
      final (s, _, _) = await _signedIn(_row(role: 'admin'));
      expect(s.canEditChildren('c2'), isTrue);
      expect(s.canTakeAttendance('c2'), isTrue);
      expect(s.canManageCompetitions, isTrue);
      expect(s.canAddChildren, isTrue);
      expect(s.homeClassScope, isNull);
    });

    test('another role ignores a leftover list', () async {
      final (s, _, _) = await _signedIn(
          _row(role: 'general_servant', permissions: ['events_all']));
      expect(s.can(_events), isFalse);
    });

    test('switches taken away show after a refresh', () async {
      final (s, auth, _) =
          await _signedIn(_row(permissions: ['view_all_classes']));
      auth.row = _row();
      await s.refreshAll();
      expect(s.visibleClasses, s.myClasses);
      expect(s.canViewAllClasses, isFalse);
    });

    test('a served-class read that fails opens the app, view only', () async {
      final auth = _Auth(_row(permissions: ['view_all_classes']));
      final session = SessionController(
        auth: auth,
        classes: _Classes()..fails = true,
        attendance: const _Years(),
        cleanup: _Cleanup(),
      );
      addTearDown(session.dispose);
      await session.load();
      expect(session.status, SessionStatus.ready);
      expect(session.myClasses, isEmpty);
      expect(_ids(session.visibleClasses), ['c1', 'c2']);
    });

    test('a later failed read keeps what was known', () async {
      final (s, _, classes) =
          await _signedIn(_row(permissions: ['view_all_classes']));
      classes.fails = true;
      await s.refreshAll();
      expect(_ids(s.myClasses), ['c1']);
    });

    test('a plain servant is not limited by the class list', () async {
      // A class that is archived is missing from the list, as before.
      final (s, _, _) = await _signedIn(_row());
      expect(s.canEditChildren('archived'), isTrue);
      expect(s.canTakeAttendance('archived'), isTrue);
      expect(s.canHandleEvents('archived'), isTrue);
      expect(s.isOutsideClass('archived'), isFalse);
    });

    test('the caller names follow the own class', () async {
      await _signedIn(_row(permissions: ['view_all_classes']));
      expect(CallerIdService.classScope, {'c1'});
      await _signedIn(_row());
      expect(CallerIdService.classScope, isNull);
    });

    test('refreshing the classes keeps the split', () async {
      final (s, _, _) =
          await _signedIn(_row(permissions: ['view_all_classes']));
      await s.refreshClasses();
      expect(_ids(s.myClasses), ['c1']);
      expect(_ids(s.visibleClasses), ['c1', 'c2']);
    });
  });
}
