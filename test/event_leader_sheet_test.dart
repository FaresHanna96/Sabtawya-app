import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/repositories/event_hub_repository.dart';
import 'package:sabtawya/features/events/event_leader_sheet.dart';

class _Repo extends EventHubRepository {
  final leaders = <(String, String?)>[];

  @override
  Future<List<HubServant>> servants() async => const [
        (id: 's1', name: 'مريم'),
        (id: 's2', name: 'مينا'),
      ];

  @override
  Future<void> setLeader(String eventId, String? servantId) async =>
      leaders.add((eventId, servantId));
}

Future<bool?> _open(WidgetTester t, _Repo repo, {String? current}) async {
  bool? result;
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) =>
        Directionality(textDirection: TextDirection.rtl, child: app!),
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => result = await showLeaderPicker(
            context,
            eventId: 'e1',
            currentId: current,
            repo: repo,
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('lists the servants and names the one tapped', (t) async {
    final repo = _Repo();
    await _open(t, repo);
    expect(find.text('مريم'), findsOneWidget);
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text(AppStrings.eventNoLeaderOption), findsNothing);
    await t.tap(find.text('مينا'));
    await t.pumpAndSettle();
    expect(repo.leaders, [('e1', 's2')]);
  });

  testWidgets('with a leader set, «بدون قائد» clears it', (t) async {
    final repo = _Repo();
    await _open(t, repo, current: 's1');
    await t.tap(find.text(AppStrings.eventNoLeaderOption));
    await t.pumpAndSettle();
    expect(repo.leaders, [('e1', null)]);
  });
}
