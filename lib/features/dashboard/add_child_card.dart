import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/session_controller.dart';
import '../children/child_form_screen.dart';

/// «إضافة مخدوم» on the servant home: one tap to the new-child form, on their
/// own class when they serve one. Nothing for who may not add children (a
/// general servant). The home reloads by itself after a save.
class AddChildCard extends StatelessWidget {
  const AddChildCard({super.key, this.onAdd});

  /// Tests give their own; the class is null when there are several.
  final void Function(String? classId)? onAdd;

  void _open(BuildContext context, String? classId) {
    Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => ChildFormScreen(initialClassId: classId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    if (!session.canAddChildren) return const SizedBox.shrink();
    final classes = session.myClasses;
    final only = classes.length == 1 ? classes.first : null;
    final hint = only == null
        ? AppStrings.homeAddChildHint
        : AppStrings.homeAddChildTo(only.className);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        button: true,
        label: '${AppStrings.addChild}. $hint',
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              // From the start (the right) to the end, behind the icon first.
              gradient: const LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [AppColors.skyTint, AppColors.card],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.sky.withValues(alpha: 0.35)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => onAdd != null
                  ? onAdd!(only?.classId)
                  : _open(context, only?.classId),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.child_care_rounded,
                          size: 28, color: AppColors.skyText),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            AppStrings.addChild,
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            hint,
                            style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: AppGradients.navyHeader,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.navy.withValues(alpha: 0.25),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.add_rounded,
                          size: 26, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
