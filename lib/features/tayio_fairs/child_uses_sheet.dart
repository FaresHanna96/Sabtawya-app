import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/tayio_fair.dart';
import '../../state/session_controller.dart';
import 'child_initial.dart';
import 'spend_actions.dart';

/// A child who came, from the معرض's page: what they used here, each with
/// «تعديل» / «إلغاء» for whoever may change it.
Future<void> showChildUses(
  BuildContext context,
  TayioFair fair,
  FairChild child,
  List<FairSpend> spends, {
  DateTime? today,
}) {
  return showModalBottomSheet<void>(
    context: context,
    // Over the bottom bar too, so nothing is behind it.
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => ChildUsesSheet(
      fair: fair,
      child: child,
      spends: [
        for (final s in spends)
          if (s.childId == child.childId) s,
      ],
      today: today ?? DateTime.now(),
    ),
  );
}

class ChildUsesSheet extends StatefulWidget {
  const ChildUsesSheet({
    super.key,
    required this.fair,
    required this.child,
    required this.spends,
    required this.today,
  });

  final TayioFair fair;
  final FairChild child;

  /// This child's uses at this معرض.
  final List<FairSpend> spends;
  final DateTime today;

  @override
  State<ChildUsesSheet> createState() => _ChildUsesSheetState();
}

class _ChildUsesSheetState extends State<ChildUsesSheet> {
  late final List<FairSpend> _spends = [...widget.spends];
  late int _available = widget.child.available;

  Future<void> _edit(FairSpend s) async {
    final amount = await showEditSpend(context, s, max: _available + s.amount);
    if (amount == null || !mounted) return;
    final me = context.read<SessionController>().profile?.fullName ?? '';
    setState(() {
      final i = _spends.indexOf(s);
      if (i >= 0) _spends[i] = s.editedTo(amount, editor: me);
      _available += s.amount - amount;
    });
  }

  Future<void> _undo(FairSpend s) async {
    if (!await undoSpend(context, s) || !mounted) return;
    setState(() {
      _spends.remove(s);
      _available += s.amount;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final c = widget.child;
    final used = _spends.fold<int>(0, (sum, s) => sum + s.amount);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ChildInitial(name: c.childName, size: 46, came: used > 0),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.childName,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    Text(
                      used > 0
                          ? AppStrings.fairSpent(used)
                          : AppStrings.fairBoxNotYet,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.success),
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  const Text(AppStrings.fairHas,
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  Text('$_available',
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: AppColors.goldText)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(AppStrings.fairChildUses,
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          if (_spends.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(AppStrings.fairNoSpends,
                  style: TextStyle(color: AppColors.muted)),
            ),
          for (final s in _spends)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              decoration: BoxDecoration(
                color: AppColors.goldTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Text('−${s.amount}',
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: AppColors.goldText)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      spendLine(s, AppDateUtils.formatDate(s.createdAt)),
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.muted),
                    ),
                  ),
                  if (canChangeSpend(session, widget.fair, s, widget.today))
                    SpendActions(
                      onEdit: () => _edit(s),
                      onUndo: () => _undo(s),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(AppStrings.fairDoneClose),
          ),
        ],
      ),
    );
  }
}
