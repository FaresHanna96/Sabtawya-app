import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../utils/ui.dart';

/// Asks "تجاهل التعديلات؟" before leaving a form with unsaved changes (back
/// button, back gesture, app-bar arrow). Saving pops the screen itself with
/// Navigator.pop, which this guard does not block.
///
/// [dirty] is true once the user changed something; forms set it from
/// Form.onChanged (and from any picker that is not a form field).
///
/// Every form has one, so it also marks its page as a form: the app's bottom
/// bar steps aside while a form is on top, giving the form the whole screen
/// (see [formRoutes]).
class UnsavedChangesGuard extends StatefulWidget {
  const UnsavedChangesGuard({
    super.key,
    required this.dirty,
    required this.child,
    this.hidesShellBar = true,
  });

  final bool dirty;
  final Widget child;

  /// Whether the page counts as a form that hides the app's bottom bar.
  final bool hidesShellBar;

  /// Counts the times someone chose to keep editing, so a tab asked for from
  /// the bottom bar is forgotten.
  static final ValueNotifier<int> kept = ValueNotifier<int>(0);

  /// The pages showing a form right now. The shell hides its bottom bar while
  /// the page on top is one of them.
  static final ValueNotifier<Set<Route<dynamic>>> formRoutes =
      ValueNotifier<Set<Route<dynamic>>>(const <Route<dynamic>>{});

  @override
  State<UnsavedChangesGuard> createState() => _UnsavedChangesGuardState();
}

class _UnsavedChangesGuardState extends State<UnsavedChangesGuard> {
  Route<dynamic>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(UnsavedChangesGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hidesShellBar != widget.hidesShellBar) _sync();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  void _sync() {
    final route = widget.hidesShellBar ? ModalRoute.of(context) : null;
    if (identical(route, _route)) return;
    _forget();
    _route = route;
    if (route != null) {
      UnsavedChangesGuard.formRoutes.value = {
        ...UnsavedChangesGuard.formRoutes.value,
        route,
      };
    }
  }

  void _forget() {
    final route = _route;
    if (route == null) return;
    _route = null;
    UnsavedChangesGuard.formRoutes.value = {
      ...UnsavedChangesGuard.formRoutes.value,
    }..remove(route);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await Ui.confirm(
          context,
          title: AppStrings.unsavedChanges,
          message: AppStrings.unsavedChangesBody,
          confirmLabel: AppStrings.discard,
          destructive: true,
        );
        if (!discard) {
          UnsavedChangesGuard.kept.value++;
        } else if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: widget.child,
    );
  }
}
