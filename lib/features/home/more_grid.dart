import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import 'more_entries.dart';

/// Places as tiles, three in a row: at the top of المزيد and under the empty
/// search.
class MoreGrid extends StatelessWidget {
  const MoreGrid({
    super.key,
    required this.entries,
    required this.countOf,
    required this.onOpen,
  });

  final List<MoreEntry> entries;

  /// What is waiting in each, as a badge; zero shows nothing.
  final int Function(MoreEntry) countOf;
  final void Function(MoreEntry) onOpen;

  static const _perRow = 3;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var r = 0; r < entries.length; r += _perRow) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = r; i < r + _perRow; i++) ...[
                  if (i > r) const SizedBox(width: 10),
                  Expanded(
                    child: i < entries.length
                        ? _Tile(
                            entry: entries[i],
                            count: countOf(entries[i]),
                            onOpen: onOpen,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.entry, required this.count, required this.onOpen});

  final MoreEntry entry;
  final int count;
  final void Function(MoreEntry) onOpen;

  static const _titleSize = 12.5;
  static const _titleHeight = 1.3;

  @override
  Widget build(BuildContext context) {
    final color = entry.color;
    final openNow = entry.count == MoreCount.openFair && count > 0;
    return Bounce(
      onTap: () => onOpen(entry),
      child: Material(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onOpen(entry),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.18)),
              color: color.withValues(alpha: 0.05),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _CountBadge(
                  count: openNow ? 0 : count,
                  color: color,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.4, end: 1),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.elasticOut,
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: Icon(entry.icon, size: 22, color: color),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                // Room for two lines on every tile, so a one-line name
                // gives a tile (and its row) the same size as a two-line
                // one. Never cut: a longer name still makes its row taller.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        MediaQuery.textScalerOf(context).scale(_titleSize) *
                            _titleHeight *
                            2,
                  ),
                  child: Center(
                    child: Text(
                      entry.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: _titleSize,
                        fontWeight: FontWeight.w700,
                        height: _titleHeight,
                      ),
                    ),
                  ),
                ),
                if (openNow) ...[
                  const SizedBox(height: 4),
                  const _OpenNow(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «مفتوح» on the معارض tile while one is open.
class _OpenNow extends StatelessWidget {
  const _OpenNow();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(
          color: AppColors.success,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          AppStrings.fairStatusOpen,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      );
}

/// A number on the corner of a tile's icon; nothing at zero.
class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.count,
    required this.color,
    required this.child,
  });

  final int count;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return child;
    return Badge(
      label: Text(count > 99 ? '99+' : '$count'),
      backgroundColor: color,
      textColor: Colors.white,
      offset: const Offset(6, -4),
      child: child,
    );
  }
}
