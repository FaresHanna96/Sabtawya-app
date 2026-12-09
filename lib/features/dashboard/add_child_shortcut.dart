import 'package:flutter/material.dart';

import '../../data/models/school_class.dart';
import '../../state/session_controller.dart';
import '../children/child_form_screen.dart';

/// «أضف مخدوم جديد» from the home (the button on [HomeStatusCard]): who may,
/// the class it goes into, and the form.
class AddChildShortcut {
  const AddChildShortcut._();

  /// The servant's only class: the form opens on it. Null for the admin or
  /// several classes (the form asks).
  static ClassOverview? onlyClass(SessionController session) {
    if (session.isAdmin) return null;
    final mine = session.myClasses;
    return mine.length == 1 ? mine.first : null;
  }

  /// Null when this person may not add children (no button).
  static VoidCallback? action(
    BuildContext context,
    SessionController session, {
    VoidCallback? onAdded,
  }) {
    if (!session.canAddChildren) return null;
    final only = onlyClass(session);
    return () async {
      final added = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => ChildFormScreen(initialClassId: only?.classId),
        ),
      );
      if (added == true) onAdded?.call();
    };
  }
}
