import 'package:flutter/material.dart';

/// Builds with whether the phone's keyboard is open, again on each change.
///
/// Read from the screen itself: a Scaffold takes the keyboard out of the
/// MediaQuery of its body.
class KeyboardOpenBuilder extends StatefulWidget {
  const KeyboardOpenBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool open) builder;

  @override
  State<KeyboardOpenBuilder> createState() => _KeyboardOpenBuilderState();
}

class _KeyboardOpenBuilderState extends State<KeyboardOpenBuilder>
    with WidgetsBindingObserver {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _open = View.of(context).viewInsets.bottom > 0;
  }

  @override
  void didChangeMetrics() {
    final open = View.of(context).viewInsets.bottom > 0;
    if (open != _open) setState(() => _open = open);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _open);
}

/// Filters and tabs that stay fixed above a list: out of the way while the
/// keyboard is open, so what is searched for has the room.
class HideWithKeyboard extends StatelessWidget {
  const HideWithKeyboard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => KeyboardOpenBuilder(
        builder: (_, open) =>
            Visibility(visible: !open, maintainState: true, child: child),
      );
}
