import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/update_service.dart';
import '../../state/session_controller.dart';
import '../home/more_entries.dart';
import '../home/update_check.dart';
import 'app_search.dart';

MoreRole moreRoleOf(SessionController session) => session.isAdmin
    ? MoreRole.admin
    : session.isGeneralServant
        ? MoreRole.generalServant
        : MoreRole.servant;

/// The one search, from the top bar and from المزيد: this person's pages, the
/// children they follow, the classes and, for an admin, the servants.
Future<void> openAppSearch(
  BuildContext context, {
  ValueChanged<AppUpdate>? onUpdateFound,
}) {
  final session = context.read<SessionController>();
  return showSearch<void>(
    context: context,
    delegate: AppSearchDelegate(
      classes: session.visibleClasses,
      isAdmin: session.isAdmin,
      childScope: session.homeClassScope,
      role: moreRoleOf(session),
      competitions: session.canManageCompetitions,
      onOpenPage: (context, entry) =>
          openMoreEntry(context, entry, onUpdateFound: onUpdateFound),
    ),
  );
}

bool _checkingUpdates = false;

/// Opens a page of المزيد, or runs its action.
Future<void> openMoreEntry(
  BuildContext context,
  MoreEntry entry, {
  ValueChanged<AppUpdate>? onUpdateFound,
}) async {
  final screen = entry.open;
  if (screen != null) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => screen()),
    );
  }
  if (entry.id != MoreCatalog.updatesId || _checkingUpdates) return;
  _checkingUpdates = true; // a second tap waits for the first answer
  final navigator = Navigator.of(context);
  try {
    await checkForUpdatesNow(
      context,
      onFound: (update) {
        // The shell's banner installs it, so the search gets out of its way.
        navigator.popUntil((route) => route.isFirst);
        onUpdateFound?.call(update);
      },
    );
  } finally {
    _checkingUpdates = false;
  }
}
