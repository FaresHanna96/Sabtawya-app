import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/attendance.dart';

/// The thin bar that fills with the share of children present.
class AttendanceBar extends StatelessWidget {
  const AttendanceBar({
    super.key,
    required this.present,
    required this.total,
    this.color = AppColors.success,
  });

  final int present;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: total == 0 ? 0.0 : present / total),
        duration: reduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => LinearProgressIndicator(
          value: v,
          minHeight: 5,
          backgroundColor: AppColors.navy.withValues(alpha: 0.07),
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
    );
  }
}

/// Which children the sheet lists, by whether any activity is ticked.
enum AttendancePresence {
  all(AppStrings.all),
  attended(AppStrings.attendedChip),
  absent(AppStrings.notAttendedChip),

  /// No saved row and no mark: not absent, just not taken yet.
  unmarked(AppStrings.notMarkedYetChip);

  const AttendancePresence(this.label);

  final String label;

  /// Where a child stands by the marks on screen; never [all].
  static AttendancePresence of(AttendanceEntry e) => e.isPresent
      ? attended
      : e.isRecorded
          ? absent
          : unmarked;

  /// How many children stand in each: the last three always add up to [all].
  static Map<AttendancePresence, int> countsOf(List<AttendanceEntry> entries) {
    final counts = {for (final p in values) p: 0};
    counts[all] = entries.length;
    for (final e in entries) {
      counts.update(of(e), (n) => n + 1);
    }
    return counts;
  }
}

/// «الكل / حضور / غياب / لسه» as one pill, each with its number of children;
/// the highlight slides to the chosen one. «غياب» and «لسه» show only while
/// they have children (or are the one chosen).
class AttendancePresenceBar extends StatelessWidget {
  const AttendancePresenceBar({
    super.key,
    required this.value,
    required this.counts,
    required this.onChanged,
  });

  final AttendancePresence value;
  final Map<AttendancePresence, int> counts;
  final ValueChanged<AttendancePresence> onChanged;

  List<AttendancePresence> get _shown => [
        for (final p in AttendancePresence.values)
          if (p == value ||
              p == AttendancePresence.all ||
              p == AttendancePresence.attended ||
              (counts[p] ?? 0) > 0)
            p,
      ];

  @override
  Widget build(BuildContext context) {
    final all = _shown;
    // -1 is the first segment's side, 1 the last's (mirrored in Arabic).
    final side = all.indexOf(value) * 2 / (all.length - 1) - 1;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: AlignmentDirectional(side, 0),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / all.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(23),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.14),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Row(
              children: [for (final p in all) Expanded(child: _segment(p))],
            ),
          ),
        ],
      ),
    );
  }

  Widget _segment(AttendancePresence p) {
    final on = p == value;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        key: ValueKey('presence-${p.name}'),
        borderRadius: BorderRadius.circular(23),
        onTap: () => onChanged(p),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${p.label}  ${counts[p] ?? 0}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: on ? AppColors.navy : AppColors.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thing «خيارات» offers.
class AttendanceAction {
  const AttendanceAction({
    required this.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.danger = false,
  });

  final Key key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final bool danger;
}

/// What the save button says: before the tap what it will write, after it
/// what was written.
class SaveLabel {
  const SaveLabel(this.title, {this.detail, this.saved = false});

  final String title;
  final String? detail;

  /// Everything on screen is saved: green, and nothing to press.
  final bool saved;
}

/// The bar fixed under the list, «خيارات» and the save: it covers no child.
class AttendanceDock extends StatelessWidget {
  const AttendanceDock({
    super.key,
    required this.actions,
    required this.showSave,
    this.onSave,
    this.save = const SaveLabel(AppStrings.saveNow),
    this.note,
  });

  final List<AttendanceAction> actions;

  /// Off for who may not write this sheet.
  final bool showSave;

  /// Null while there is nothing to save.
  final VoidCallback? onSave;
  final SaveLabel save;

  /// Lines to read under the choices (the recorded count and points).
  final String? note;

  Future<void> _open(BuildContext context) async {
    final picked = await showModalBottomSheet<AttendanceAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final a in actions)
                ListTile(
                  key: a.key,
                  enabled: a.enabled,
                  leading: Icon(a.icon),
                  title: Text(a.label),
                  iconColor: a.danger ? AppColors.danger : AppColors.navy,
                  textColor: a.danger ? AppColors.danger : null,
                  onTap: () => Navigator.of(sheet).pop(a),
                ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Text(
                    note!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    picked?.onTap();
  }

  @override
  Widget build(BuildContext context) {
    const toggle = ValueKey('attendanceActions');
    const height = Size(52, 52);
    return Material(
      color: AppColors.card,
      elevation: 6,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              if (!showSave)
                Expanded(
                  child: OutlinedButton.icon(
                    key: toggle,
                    style: OutlinedButton.styleFrom(minimumSize: height),
                    onPressed: () => _open(context),
                    icon: const Icon(Icons.more_horiz_rounded),
                    label: const Text(AppStrings.sheetActions),
                  ),
                )
              else ...[
                if (actions.isNotEmpty) ...[
                  OutlinedButton(
                    key: toggle,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 52),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => _open(context),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.more_horiz_rounded, size: 20),
                        Text(
                          AppStrings.sheetActions,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(child: _saveButton(height)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _saveButton(Size height) {
    final detail = save.detail;
    return FilledButton(
      key: const ValueKey('saveAttendance'),
      style: FilledButton.styleFrom(
        minimumSize: height,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        // Saved is an answer, not a button that is off.
        disabledBackgroundColor: save.saved ? AppColors.successTint : null,
        disabledForegroundColor:
            save.saved ? AppColors.readable(AppColors.success) : null,
      ),
      onPressed: onSave,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (save.saved) ...[
                  const Icon(Icons.done_all_rounded, size: 18),
                  const SizedBox(width: 6),
                ],
                Text(
                  save.title,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (detail != null)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                detail,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
