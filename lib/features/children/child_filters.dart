import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/arabic_sort.dart';
import '../../data/models/badges.dart';
import '../../data/models/child.dart';
import '../../data/models/reports.dart';
import '../badges/badge_look.dart';
import 'child_filter_sheet.dart';
import 'missing_info.dart';
import '../../core/widgets/search_field.dart';

enum ChildSort {
  name(AppStrings.sortNameUp, AppStrings.sortNameDown),
  age(AppStrings.sortAgeUp, AppStrings.sortAgeDown);

  const ChildSort(this._up, this._down);

  final String _up;
  final String _down;

  /// The order in words, its direction included.
  String describe({required bool ascending}) => ascending ? _up : _down;
}

/// «اعرض مين؟» in the filter sheet (one at a time).
enum QuickFilter {
  absent(AppStrings.quickAbsent),
  birthdayMonth(AppStrings.quickBirthdayMonth),
  missingInfo(AppStrings.quickMissingInfo);

  const QuickFilter(this.label);

  final String label;
}

/// The filter state shared by the children list and the class details page.
///
/// Kept immutable so a screen can hold one field and rebuild from
/// `filter.copyWith(...)` instead of juggling several booleans.
class ChildFilter {
  const ChildFilter({
    this.query = '',
    this.gender,
    this.inactiveOnly = false,
    this.badge,
    this.quick,
    this.sort = ChildSort.name,
    this.ascending = true,
  });

  final String query;
  final Gender? gender;

  /// The «غير النشطين» chip: only the inactive children instead of the active.
  final bool inactiveOnly;

  /// Only the children who earned this badge (admin and general servant).
  final KidBadge? badge;

  /// One of the quick chips: absent, birthday this month, missing data.
  final QuickFilter? quick;
  final ChildSort sort;
  final bool ascending;

  /// Whether anything beyond the default ordering is narrowing the list.
  bool get isNarrowing =>
      query.trim().isNotEmpty ||
      gender != null ||
      inactiveOnly ||
      badge != null ||
      quick != null;

  /// In another order than the usual one, names from أ to ي.
  bool get isSorted => sort != ChildSort.name || !ascending;

  /// How many things differ from the plain list, the search aside.
  int get changes => [
        gender != null,
        inactiveOnly,
        badge != null,
        quick != null,
        isSorted,
      ].where((on) => on).length;

  ChildFilter copyWith({
    String? query,
    Gender? gender,
    bool clearGender = false,
    bool? inactiveOnly,
    KidBadge? badge,
    bool clearBadge = false,
    QuickFilter? quick,
    bool clearQuick = false,
    ChildSort? sort,
    bool? ascending,
  }) =>
      ChildFilter(
        query: query ?? this.query,
        gender: clearGender ? null : (gender ?? this.gender),
        inactiveOnly: inactiveOnly ?? this.inactiveOnly,
        badge: clearBadge ? null : (badge ?? this.badge),
        quick: clearQuick ? null : (quick ?? this.quick),
        sort: sort ?? this.sort,
        ascending: ascending ?? this.ascending,
      );

  /// The children «محتاج افتقاد» shows: absent the last Saturday or more in a
  /// row, the same children whose card says «غاب N».
  static Set<String> absentIdsOf(Iterable<ChildStreak> streaks) => {
        for (final s in streaks)
          if (s.absentStreak >= 1) s.childId,
      };

  /// How many of [source] the active / inactive switch leaves, before anything
  /// else narrows: the total in «عرض X / Y».
  int poolSize(Iterable<Child> source) =>
      source.where((child) => child.isActive != inactiveOnly).length;

  /// Applies the search text, gender, and ordering in memory.
  ///
  /// Active or inactive children are picked here as well as in the query, so
  /// toggling the switch does not need a round trip when the caller already
  /// fetched them.
  ///
  /// [holders] are the ids of the children who earned [badge]; while it is
  /// still loading (null) the badge does not narrow anything.
  ///
  /// [absentIds] are the children absent one Saturday or more in a row; while
  /// they load (null) the «محتاج افتقاد» chip does not narrow anything. [now]
  /// is the day «عيد ميلاده الشهر ده» counts from.
  List<Child> apply(
    List<Child> source, {
    Set<String>? holders,
    Set<String>? absentIds,
    DateTime? now,
  }) {
    final month = (now ?? DateTime.now()).month;
    final result = source.where((child) {
      if (child.isActive == inactiveOnly) return false;
      if (gender != null && child.gender != gender) return false;
      if (badge != null && holders != null && !holders.contains(child.id)) {
        return false;
      }
      switch (quick) {
        case QuickFilter.absent:
          if (absentIds != null && !absentIds.contains(child.id)) return false;
        case QuickFilter.birthdayMonth:
          if (child.birthDate?.month != month) return false;
        case QuickFilter.missingInfo:
          if (MissingInfo.filter([child], null).isEmpty) return false;
        case null:
          break;
      }
      return child.matches(query);
    }).toList();

    result.sort((a, b) {
      // Children with no birth date sort last either way.
      if (sort == ChildSort.age && (a.ageYears == null || b.ageYears == null)) {
        return _compareNullableInt(a.ageYears, b.ageYears);
      }
      final comparison = switch (sort) {
        // In Arabic alphabet order, letter variants together.
        ChildSort.name => ArabicSort.compare(a.fullName, b.fullName),
        ChildSort.age => a.ageYears!.compareTo(b.ageYears!),
      };
      return ascending ? comparison : -comparison;
    });

    return result;
  }

  static int _compareNullableInt(int? a, int? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }
}

/// The search, one «فلتر» button beside it that opens every filter in a sheet,
/// and under them what is on now: a chip each, tapped to take it off.
class ChildFilterBar extends StatelessWidget {
  const ChildFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    required this.searchController,
    this.resultCount,
    this.totalCount,
    this.showGender = true,
    this.showBadges = false,
  });

  /// Offers the badge filter (admin and general servant only).
  final bool showBadges;

  /// Off for a class of only boys or only girls, where it does nothing.
  final bool showGender;

  final ChildFilter filter;
  final ValueChanged<ChildFilter> onChanged;
  final TextEditingController searchController;
  final int? resultCount;
  final int? totalCount;

  Future<void> _open(BuildContext context) async {
    final next = await showChildFilterSheet(
      context,
      filter: filter,
      showGender: showGender,
      showBadges: showBadges,
    );
    if (next != null) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final f = filter;
    final on = <(String, ChildFilter)>[
      if (f.quick != null) (f.quick!.label, f.copyWith(clearQuick: true)),
      if (f.gender != null)
        (
          f.gender == Gender.boy ? AppStrings.boys : AppStrings.girls,
          f.copyWith(clearGender: true)
        ),
      if (f.badge != null) (f.badge!.title, f.copyWith(clearBadge: true)),
      if (f.inactiveOnly)
        (AppStrings.inactiveChip, f.copyWith(inactiveOnly: false)),
      if (f.isSorted)
        (
          f.sort.describe(ascending: f.ascending),
          f.copyWith(sort: ChildSort.name, ascending: true)
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SearchField(
                    controller: searchController,
                    hint: AppStrings.searchChildHint,
                    dense: false,
                    onChanged: (value) =>
                        onChanged(filter.copyWith(query: value)),
                  ),
                ),
                const SizedBox(width: 8),
                _FilterButton(count: on.length, onTap: () => _open(context)),
              ],
            ),
          ),
          if (on.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, without) in on)
                  _OnChip(label: label, onRemove: () => onChanged(without)),
              ],
            ),
          ],
          if (resultCount != null && filter.isNarrowing) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    totalCount == null
                        ? '$resultCount ${AppStrings.resultsCount}'
                        : AppStrings.filterShowing(resultCount!, totalCount!),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    searchController.clear();
                    onChanged(const ChildFilter());
                  },
                  child: const Text(
                    AppStrings.clearFilters,
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// «فلتر», with how many are on.
class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = count > 0;
    final color = on ? Colors.white : AppColors.navy;
    return Semantics(
      button: true,
      child: Material(
        color: on ? AppColors.navy : AppColors.navy.withValues(alpha: 0.05),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: AppColors.navy.withValues(alpha: on ? 1 : 0.15)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, size: 20, color: color),
                const SizedBox(width: 6),
                Text(
                  on
                      ? '${AppStrings.filterButton} ($count)'
                      : AppStrings.filterButton,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A filter that is on; tapping it takes it off.
class _OnChip extends StatelessWidget {
  const _OnChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: AppStrings.filterRemove(label),
      excludeSemantics: true,
      child: Material(
        color: AppColors.navyTint,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onRemove,
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.close_rounded,
                    size: 16, color: AppColors.navy),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small coloured badge showing ولد / بنت.
class GenderBadge extends StatelessWidget {
  const GenderBadge({super.key, required this.gender, this.compact = false});

  final Gender gender;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = gender == Gender.boy ? AppColors.navyLight : AppColors.olive;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        gender.label,
        style: TextStyle(
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w700,
          color: AppColors.readable(color),
        ),
      ),
    );
  }
}
