import 'package:flutter/widgets.dart';

/// Bumped by a double tap on the home tab: the dashboard on view goes back
/// to its top while its data reloads.
final homeScrollToTop = ValueNotifier<int>(0);

/// Takes [controller] back to the top, if it is attached to a scroll view.
void scrollHomeToTop(ScrollController controller) {
  if (!controller.hasClients) return;
  controller.animateTo(
    0,
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOutCubic,
  );
}
