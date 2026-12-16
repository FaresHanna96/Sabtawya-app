import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// One of the files [ExportSheet] can make.
class ExportKind {
  const ExportKind({
    required this.icon,
    required this.color,
    required this.title,
    required this.format,
    this.unavailable,
  });

  const ExportKind.sheet({required this.title})
      : icon = Icons.table_chart_rounded,
        color = AppColors.success,
        format = 'Excel',
        unavailable = null;

  final IconData icon;
  final Color color;
  final String title;
  final String format;

  /// Why it can't be made now, if it can't.
  final String? unavailable;
}

/// Asks which file to make: the kinds side by side, what goes in it under
/// them, and one button that always stays in reach.
class ExportSheet extends StatelessWidget {
  const ExportSheet({
    super.key,
    required this.kinds,
    required this.selected,
    required this.onSelect,
    required this.action,
    required this.onAction,
    this.children = const [],
  });

  final List<ExportKind> kinds;
  final int selected;
  final ValueChanged<int> onSelect;
  final List<Widget> children;

  /// What the button says.
  final String action;
  /// Null when there is nothing to make of what was chosen.
  final VoidCallback? onAction;

  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) =>
      showModalBottomSheet<T>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: builder,
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      AppStrings.exportPickFile,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, kind) in kinds.indexed) ...[
                            if (i > 0) const SizedBox(width: 10),
                            Expanded(
                              child: _KindCard(
                                kind: kind,
                                selected: i == selected,
                                onTap: kind.unavailable == null
                                    ? () => onSelect(i)
                                    : null,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ...children,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: Text(action),
              ),
            ),
          ],
        ),
      );
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final ExportKind kind;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = kind.color;
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap != null ? 1 : 0.6,
        child: Material(
          color: selected ? color.withValues(alpha: 0.08) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: selected ? color : AppColors.navy.withValues(alpha: 0.12),
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(kind.icon, color: color, size: 20),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              kind.title,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              kind.format,
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (kind.unavailable case final why?) ...[
                    const SizedBox(height: 4),
                    Text(
                      why,
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
