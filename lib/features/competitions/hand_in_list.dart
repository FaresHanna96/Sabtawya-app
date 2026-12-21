import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/avatar_initial.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/class_group_header.dart';
import '../../data/services/competition_board.dart';
import '../children/child_profile_screen.dart';

/// Which children to list: all, who handed in none, or who handed in some.
enum HandInShow { all, none, some }

/// Children under their class's name (when there are several), after [header].
class HandInList extends StatelessWidget {
  const HandInList({
    super.key,
    required this.header,
    required this.classes,
    required this.shown,
    required this.card,
  });

  final List<Widget> header;

  /// Every class in the board: id to name, in order.
  final Map<String, String> classes;
  final List<BoardChild> shown;
  final Widget Function(BoardChild child) card;

  @override
  Widget build(BuildContext context) {
    final groups = groupByClass(shown, (c) => c.classId, classes.keys.toList());
    final items = <Object>[
      for (final (classId, children) in groups) ...[
        if (classes.length > 1) (classId, children.length),
        ...children,
      ],
    ];
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: items.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) => i == 0
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: header,
            )
          : switch (items[i - 1]) {
              (final String classId, final int count) => ClassGroupHeader(
                  name: classes[classId] ?? '',
                  count: count,
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                ),
              final BoardChild child => card(child),
              _ => const SizedBox.shrink(),
            },
    );
  }
}

/// «كل المخدومين 10 · لسه ماسلّموش 5 · سلّموا 5», then [classes] when several.
class HandInFilters extends StatelessWidget {
  const HandInFilters({
    super.key,
    this.noneLabel = AppStrings.competitionMissing,
    required this.show,
    required this.none,
    required this.some,
    required this.onShow,
    this.classes = const {},
    this.classIds = const {},
    this.onClasses,
  });

  /// What those who handed in none are called.
  final String noneLabel;
  final HandInShow show;
  final int none;
  final int some;
  final ValueChanged<HandInShow> onShow;
  final Map<String, String> classes;
  final Set<String> classIds;
  final ValueChanged<Set<String>>? onClasses;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _option(HandInShow.all, AppStrings.competitionAllChildren,
                  none + some, AppColors.navy, AppColors.navyTint),
              const SizedBox(width: 6),
              _option(HandInShow.none, noneLabel, none, AppColors.coralText,
                  AppColors.coralTint),
              const SizedBox(width: 6),
              _option(HandInShow.some, AppStrings.competitionHandedInTab, some,
                  AppColors.success, AppColors.successTint),
            ],
          ),
          if (classes.length > 1) ...[
            const SizedBox(height: 10),
            ClassFilterChips(
              classes: [
                for (final c in classes.entries)
                  ClassFilterOption(id: c.key, name: c.value),
              ],
              selectedIds: classIds,
              onChanged: onClasses!,
            ),
          ],
        ],
      );

  Widget _option(
          HandInShow value, String label, int count, Color color, Color tint) =>
      Expanded(
        child: HandInCount(
          label: label,
          count: count,
          selected: value == show,
          color: color,
          tint: tint,
          onTap: () => onShow(value),
        ),
      );
}

/// A big number over who it counts; a tap lists only them.
class HandInCount extends StatelessWidget {
  const HandInCount({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.tint,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;

  /// The number, and the border when chosen, on [tint].
  final Color color;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: '$label $count',
        excludeSemantics: true,
        child: Material(
          color: selected ? tint : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              width: selected ? 2 : 1,
              color: selected ? color : AppColors.navy.withValues(alpha: 0.12),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 20,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected ? color : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Under the filters when nobody is left to list.
class HandInEmpty extends StatelessWidget {
  const HandInEmpty({
    super.key,
    required this.show,
    required this.nobody,
    required this.everyone,
  });

  final HandInShow show;
  final String nobody;
  final String everyone;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 32),
        child: EmptyState(
          icon: show == HandInShow.some
              ? Icons.hourglass_bottom_rounded
              : Icons.task_alt_rounded,
          title: show == HandInShow.some ? nobody : everyone,
        ),
      );
}

/// A child's initial and name beside how they stand, in its [colour], and
/// [details] under them. Opens their page, to call or follow up.
class HandInCard extends StatelessWidget {
  const HandInCard({
    super.key,
    required this.child,
    required this.colour,
    required this.status,
    this.details = const [],
  });

  final BoardChild child;
  final Color colour;
  final String status;
  final List<Widget> details;

  @override
  Widget build(BuildContext context) {
    final words = AppColors.readable(colour);
    final tint = colour.withValues(alpha: 0.14);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ChildProfileScreen(childId: child.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration:
                      BoxDecoration(color: tint, shape: BoxShape.circle),
                  child: Text(
                    avatarInitial(child.name),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: words,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            child.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: words,
                            ),
                          ),
                        ),
                      ],
                    ),
                    ...details,
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
