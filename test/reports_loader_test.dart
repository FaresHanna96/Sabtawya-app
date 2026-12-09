// ابطال الطايو: changing the class filter reloads the numbers, and the logo
// loader covers the old ones until the new ones arrive.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/app_widgets.dart';
import 'package:sabtawya/core/widgets/class_filter_chips.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/reports/reports_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

ClassOverview _class(String id, String name) => ClassOverview(
      classId: id,
      className: name,
      sortOrder: 1,
      isActive: true,
      activeChildren: 0,
      boysCount: 0,
      girlsCount: 0,
      servantsCount: 1,
    );

// The class filter is for whoever sees every class.
class _Servant extends SessionController {
  _Servant() : super(auth: const _NoAuth());

  @override
  bool get isAdmin => true;

  @override
  List<ClassOverview> get myClasses =>
      [_class('c1', '5 بنين'), _class('c2', '6 بنات')];

  @override
  AttendanceYear? get currentYear => AttendanceYear(
        id: 'y',
        name: 'year',
        startDate: DateTime(2026, 9, 1),
        endDate: DateTime(2027, 8, 31),
        sessionWeekday: 6,
        pointsSundaySchool: 5,
        pointsVespers: 5,
        pointsMass: 5,
        pointsConfession: 5,
        maxPointsPerSession: 20,
        isCurrent: true,
      );
}

void main() {
  /// Database answers wait for this; null answers at once.
  Completer<void>? hold;
  late SupabaseClient client;

  setUp(() {
    hold = null;
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        await hold?.future;
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  testWidgets('a class filter change shows the loader until the data arrives',
      (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: _Servant(),
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: ReportsScreen(),
        ),
      ),
    ));
    await settle(tester);
    expect(find.byType(LoadingCard), findsNothing);

    // The class picker is on screen from the start (more than one class).
    final chips =
        tester.widget<ClassFilterChips>(find.byType(ClassFilterChips));

    hold = Completer<void>();
    chips.onChanged({'c1'});
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LoadingCard), findsOneWidget);

    hold!.complete();
    await settle(tester);
    expect(find.byType(LoadingCard), findsNothing);

    // Clearing the class (the picker's X) reloads too.
    hold = Completer<void>();
    await tester.tap(find.descendant(
        of: find.byType(ClassFilterChips), matching: find.byIcon(Icons.close)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LoadingCard), findsOneWidget);

    hold!.complete();
    await settle(tester);
    expect(find.byType(LoadingCard), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
