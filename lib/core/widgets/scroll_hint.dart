import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'motion.dart';

/// Says that a page goes on below: a chevron bobbing over its foot while the
/// page is at its top and does not fit. It leaves at the first scroll, and
/// takes no taps.
class ScrollHint extends StatefulWidget {
  const ScrollHint({super.key, required this.child});

  /// The scrolling page; scrollables inside it are not watched.
  final Widget child;

  @override
  State<ScrollHint> createState() => _ScrollHintState();
}

class _ScrollHintState extends State<ScrollHint> {
  bool _show = false;

  void _read(ScrollMetrics m) {
    if (m.axis != Axis.vertical) return;
    final show = m.extentBefore <= 4 && m.extentAfter > 4;
    if (show != _show) setState(() => _show = show);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // The first covers a page that has just been laid out or has grown.
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) {
            if (n.depth == 0) _read(n.metrics);
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.depth == 0) _read(n.metrics);
              return false;
            },
            child: widget.child,
          ),
        ),
        if (_show)
          Positioned(
            left: 0,
            right: 0,
            // Above a bottom bar that floats over the page.
            bottom: MediaQuery.paddingOf(context).bottom + 12,
            child: IgnorePointer(
              child: Center(
                child: Float(
                  key: const ValueKey('scrollHint'),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.keyboard_double_arrow_down_rounded,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
