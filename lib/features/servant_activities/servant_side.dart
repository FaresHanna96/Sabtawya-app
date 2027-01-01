import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../data/models/child.dart';
import '../../data/models/profile.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/servant_repository.dart';

/// Whether a servant is of «خدام ولاد» or «خدام بنات»: what the name of the
/// class they serve says («3 ولاد»), else their own gender (a خادم عام has no
/// class). Null when neither is known.
Gender? servantSide(Gender? gender, String? className) {
  final name = className ?? '';
  if (name.contains('ولاد')) return Gender.boy;
  if (name.contains('بنات')) return Gender.girl;
  return gender;
}

String servantSideLabel(Gender side) =>
    side == Gender.boy ? AppStrings.boysServants : AppStrings.girlsServants;

/// The servants of [classIds] (empty: every class) and of [side] (null: both);
/// null when neither narrows anything, so a report keeps every servant.
Future<Set<String>?> servantIdsInScope({
  required Set<String> classIds,
  Gender? side,
}) async {
  if (classIds.isEmpty && side == null) return null;
  final (assignments, people) = await (
    const ClassRepository().allAssignments(),
    side == null
        ? Future.value(const <Profile>[])
        : const ServantRepository().servants(),
  ).wait;
  final inClasses = {
    for (final a in assignments)
      if (classIds.contains(a.classId)) a.servantId,
  };
  if (side == null) return inClasses;
  final classOf = {for (final a in assignments) a.servantId: a.className};
  return {
    for (final p in people)
      if ((classIds.isEmpty || inClasses.contains(p.id)) &&
          servantSide(p.gender, classOf[p.id]) == side)
        p.id,
  };
}

/// الكل, خدام ولاد or خدام بنات: the whole choice in one row, always with one
/// of them chosen. [counts] (null is الكل) puts the number beside each.
class ServantSideSwitch extends StatelessWidget {
  const ServantSideSwitch({
    super.key,
    required this.selected,
    required this.onChanged,
    this.counts,
  });

  final Gender? selected;
  final ValueChanged<Gender?> onChanged;
  final Map<Gender?, int>? counts;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: SegmentedButton<Gender?>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            backgroundColor: Colors.white,
            foregroundColor: AppColors.navy,
            selectedBackgroundColor: AppColors.navy,
            selectedForegroundColor: Colors.white,
            side: BorderSide(color: AppColors.navy.withValues(alpha: 0.2)),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          segments: [
            for (final side in <Gender?>[null, ...Gender.values])
              ButtonSegment(value: side, label: _label(side)),
          ],
          selected: {selected},
          onSelectionChanged: (picked) {
            Haptics.select();
            onChanged(picked.first);
          },
        ),
      );

  Widget _label(Gender? side) {
    final count = counts?[side];
    // Shrinks on a narrow phone rather than being cut.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            side == null ? AppStrings.all : servantSideLabel(side),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Text('$count', style: const TextStyle(fontSize: 12)),
          ],
        ],
      ),
    );
  }
}
