import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../l10n/app_strings.dart';

/// A search box with a clear button that shows while there is text. Clearing
/// empties [controller] and reports '' through [onChanged].
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.focusNode,
    this.autofocus = false,
    this.dense = true,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool dense;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> with WidgetsBindingObserver {
  /// Left above the box at the top of the page.
  static const _gap = 12.0;

  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// The keyboard opened (or closed).
  @override
  void didChangeMetrics() => _toTop();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ownFocus?.dispose();
    super.dispose();
  }

  /// While the keyboard is open, scrolls the page so this box is at its top:
  /// the names found are right under it, not behind the keyboard. Near the end
  /// of a short page it stops at the end, where they are in sight too.
  void _toTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focus.hasFocus) return;
      if (View.of(context).viewInsets.bottom <= 0) return;
      final page = Scrollable.maybeOf(context);
      final box = context.findRenderObject();
      // Only the page's own up-and-down scrolling, never the tabs around it.
      if (page == null || page.position.axis != Axis.vertical || box == null) {
        return;
      }
      final at = RenderAbstractViewport.maybeOf(box)?.getOffsetToReveal(box, 0);
      if (at == null) return;
      final position = page.position;
      final to = (at.offset - _gap)
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      if (to != position.pixels) position.jumpTo(to);
    });
  }

  void _changed(String text) {
    widget.onChanged(text);
    // What is listed changed, and the page's length with it.
    _toTop();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) => TextField(
          controller: widget.controller,
          focusNode: _focus,
          autofocus: widget.autofocus,
          onChanged: _changed,
          textInputAction: TextInputAction.search,
          // No room asked for above the text cursor: at the top of the page it
          // would move the page at every letter.
          scrollPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          decoration: InputDecoration(
            isDense: widget.dense,
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: AppStrings.clearSearch,
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      widget.controller.clear();
                      _changed('');
                    },
                  ),
          ),
        ),
      );
}
