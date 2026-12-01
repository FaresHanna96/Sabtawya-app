// A signed-in person for the screen tests: a خادم of «c1» who may also be
// given extra rights, seeing «c2».
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream<AuthState>.empty();
}

ClassOverview testClass(String id) => ClassOverview(
      classId: id,
      className: 'فصل $id',
      sortOrder: 0,
      isActive: true,
      activeChildren: 1,
      boysCount: 1,
      girlsCount: 0,
      servantsCount: 1,
    );

class PermissionSession extends SessionController {
  PermissionSession({
    this.permissions = const {ServantPermission.viewAllClasses},
    this.served = const {'c1'},
    this.role = AppRole.servant,
  }) : super(auth: const _NoAuth());

  final Set<ServantPermission> permissions;
  final Set<String> served;
  final AppRole role;

  List<ClassOverview> get _all => [testClass('c1'), testClass('c2')];

  @override
  Profile get profile => Profile(
        id: 'u1',
        fullName: 'خادم',
        role: role,
        isActive: true,
        permissions: permissions,
      );

  @override
  bool get isAdmin => role == AppRole.admin;

  @override
  bool get isGeneralServant => role == AppRole.generalServant;

  @override
  List<ClassOverview> get myClasses => role == AppRole.servant
      ? [
          for (final c in _all)
            if (served.contains(c.classId)) c,
        ]
      : _all;

  @override
  List<ClassOverview> get visibleClasses => hasExtraView ? _all : myClasses;
}
