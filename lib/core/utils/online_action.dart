import 'package:flutter/widgets.dart';

import '../services/connectivity_service.dart';
import 'ui.dart';

/// Runs [action] behind the loading barrier, but only while the phone is
/// online: offline it says [offlineMessage] and does nothing. True when
/// [action] completed.
///
/// For what must not be queued: an answer, a reminder or an announcement that
/// would reach people hours later. Shared by both «جاي معانا؟» (the event's
/// and the announcement's question) and their reminders.
Future<bool> runOnline(
  BuildContext context,
  Future<void> Function() action, {
  required String offlineMessage,
  bool changes = true,
}) async {
  if (!ConnectivityService.instance.isOnline) {
    Ui.info(context, offlineMessage);
    return false;
  }
  return Ui.runGuarded(context, action, changes: changes);
}
