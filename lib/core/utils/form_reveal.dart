import 'package:flutter/widgets.dart';

/// Validates the form and, when something is wrong, scrolls to the first such
/// field so its message is seen (the save button is usually far below it).
///
/// The form must sit in a [FormScroll].
bool validateAndReveal(GlobalKey<FormState> key) {
  final form = key.currentState;
  if (form == null) return false;
  final wrong = form.validateGranularly();
  if (wrong.isEmpty) return true;
  Scrollable.ensureVisible(
    wrong.first.context,
    alignment: 0.1,
    duration: const Duration(milliseconds: 250),
  );
  return false;
}

/// The scrolling body of a form. Unlike a [ListView] it keeps every field
/// built: a lazy list drops a field scrolled far away, and a dropped field is
/// not checked when saving.
class FormScroll extends StatelessWidget {
  const FormScroll({super.key, required this.padding, required this.children});

  final EdgeInsetsGeometry padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
}
