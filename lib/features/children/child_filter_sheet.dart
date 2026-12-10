import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../data/models/badges.dart';
import '../../data/models/child.dart';
import '../badges/badge_look.dart';
import 'child_filters.dart';

/// Every filter of a children list in one sheet. Each section is one question
/// with one answer, and starts on the answer that hides nobody. «تم» gives the
/// new filter; closing the sheet any other way gives null.
Future<ChildFilter?> showChildFilterSheet(
  BuildContext context, {
  required ChildFilter filter,
  required bool showGender,
  required bool showBadges,
}) =>
    showModalBottomSheet<ChildFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ChildFilterSheet(
        initial: filter,
        showGender: showGender,
        showBadges: showBadges,
      ),
    );

class _ChildFilterSheet extends StatefulWidget {
  const _ChildFilterSheet({
    required this.initial,
    required this.showGender,
    required this.showBadges,
  });

  final ChildFilter initial;
  final bool showGender;
  final bool showBadges;

  @override
  State<_ChildFilterSheet> createState() => _ChildFilterSheetState();
}

class _ChildFilterSheetState extends State<_ChildFilterSheet> {
  late ChildFilter _filter = widget.initial;

  void _set(ChildFilter next) {
    Haptics.select();
    setState(() => _filter = next);
  }

  @override
  Widget build(BuildContext context) {
    final f = _filter;
    return SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _section(AppStrings.filterShowOnly, [
                      _choice(AppStrings.all, f.quick == null,
                          () => _set(f.copyWith(clearQuick: true))),
                      for (final q in QuickFilter.values)
                        _choice(q.label, f.quick == q,
                            () => _set(f.copyWith(quick: q))),
                    ]),
                    if (widget.showGender)
                      _section(AppStrings.filterGender, [
                        _choice(AppStrings.all, f.gender == null,
                            () => _set(f.copyWith(clearGender: true))),
                        _choice(AppStrings.boys, f.gender == Gender.boy,
                            () => _set(f.copyWith(gender: Gender.boy))),
                        _choice(AppStrings.girls, f.gender == Gender.girl,
                            () => _set(f.copyWith(gender: Gender.girl))),
                      ]),
                    _section(AppStrings.filterStatus, [
                      _choice(AppStrings.filterActive, !f.inactiveOnly,
                          () => _set(f.copyWith(inactiveOnly: false))),
                      _choice(AppStrings.inactiveChip, f.inactiveOnly,
                          () => _set(f.copyWith(inactiveOnly: true))),
                    ]),
                    _section(AppStrings.sortBy, [
                      for (final sort in ChildSort.values)
                        for (final up in const [true, false])
                          _choice(
                              sort.describe(ascending: up),
                              f.sort == sort && f.ascending == up,
                              () =>
                                  _set(f.copyWith(sort: sort, ascending: up))),
                    ]),
                    if (widget.showBadges)
                      _section(AppStrings.filterBadge, [
                        _choice(AppStrings.all, f.badge == null,
                            () => _set(f.copyWith(clearBadge: true))),
                        for (final b in KidBadge.values)
                          _choice(b.title, f.badge == b,
                              () => _set(f.copyWith(badge: b)),
                              icon: b.icon, iconColor: b.color),
                      ]),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  if (f.changes > 0) ...[
                    // Shares the row, so large text never squeezes «تم».
                    Expanded(
                      flex: 2,
                      child: TextButton(
                        // The search text is not the sheet's to clear.
                        onPressed: () => _set(ChildFilter(query: f.query)),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(AppStrings.clearFilters),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 3,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(f),
                      child: const Text(AppStrings.done),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> choices) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: choices),
          ],
        ),
      );

  Widget _choice(
    String label,
    bool selected,
    VoidCallback onTap, {
    IconData? icon,
    Color? iconColor,
  }) =>
      Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.navy : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: selected
                  ? AppColors.navy
                  : AppColors.navy.withValues(alpha: 0.18),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 42, minWidth: 64),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon,
                        size: 18, color: selected ? Colors.white : iconColor),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppColors.navyDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
