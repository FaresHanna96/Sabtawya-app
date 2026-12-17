import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';

/// One class about to be saved: how many came and how many will be absent.
typedef ClassSaveLine = ({String name, int came, int absent});

/// What saving writes while several classes are on screen: each class with a
/// mark, then the ones left as they are. True only when confirmed.
Future<bool> showAttendanceSaveSheet(
  BuildContext context, {
  required String day,
  required List<ClassSaveLine> saving,
  required List<String> notSaved,
}) async {
  final yes = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AttendanceSaveSheet(
      day: day,
      saving: saving,
      notSaved: notSaved,
    ),
  );
  return yes ?? false;
}

class AttendanceSaveSheet extends StatelessWidget {
  const AttendanceSaveSheet({
    super.key,
    required this.day,
    required this.saving,
    required this.notSaved,
  });

  final String day;
  final List<ClassSaveLine> saving;
  final List<String> notSaved;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The classes scroll; the two buttons are always in reach.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      AppStrings.confirmSaveTitle(
                        saving.length == 1
                            ? saving.single.name
                            : AppStrings.classesWord(saving.length),
                      ),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppStrings.confirmSaveBody(day),
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final c in saving) _line(c),
                    if (notSaved.isNotEmpty) _notSaved(),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            FilledButton(
              key: const ValueKey('confirmSave'),
              style: FilledButton.styleFrom(minimumSize: const Size(52, 50)),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(AppStrings.saveNow),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(AppStrings.cancel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(ClassSaveLine c) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppColors.navy.withValues(alpha: 0.08)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                c.name,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              AppStrings.countsLine(c.came, c.absent),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                // A class where nobody came is worth a second look.
                color: c.came == 0 ? AppColors.danger : AppColors.navy,
              ),
            ),
          ],
        ),
      );

  Widget _notSaved() => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.navy.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              AppStrings.classesNotSaved,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              notSaved.join('، '),
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      );
}
