import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';

/// «سجل الاستخدام»: every spend at [fair], with «إلغاء» on the ones the reader may
/// cancel (their own, or all for a manager) while the معرض is open.
Future<void> showSpendsSheet(
  BuildContext context,
  TayioFair fair,
  List<FairSpend> spends, {
  DateTime? today,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _SpendsSheet(
      fair: fair,
      spends: spends,
      today: today ?? DateTime.now(),
    ),
  );
}

class _SpendsSheet extends StatefulWidget {
  const _SpendsSheet({
    required this.fair,
    required this.spends,
    required this.today,
  });

  final TayioFair fair;
  final List<FairSpend> spends;
  final DateTime today;

  @override
  State<_SpendsSheet> createState() => _SpendsSheetState();
}

class _SpendsSheetState extends State<_SpendsSheet> {
  late final List<FairSpend> _spends = [...widget.spends];

  Future<void> _cancel(FairSpend s) async {
    final yes = await Ui.confirm(context,
        title: '${s.childName} · −${s.amount}',
        message: AppStrings.fairCancelSpend);
    if (!yes || !mounted) return;
    final ok = await Ui.runGuarded(
        context, () => const TayioFairRepository().cancelSpend(s.id));
    if (ok && mounted) setState(() => _spends.remove(s));
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final open = widget.fair.statusOn(widget.today) == FairStatus.open;
    final me = session.profile?.id;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                AppStrings.fairSpendLog(_spends.length).replaceAll(' ›', ''),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            if (_spends.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(AppStrings.fairNoSpends,
                    style: TextStyle(color: AppColors.muted)),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in _spends)
                      ListTile(
                        title: Text(s.childName),
                        subtitle: Text(
                            '${s.recorderName.isEmpty ? '' : '${s.recorderName} · '}'
                            '${AppDateUtils.formatDate(s.createdAt)}'),
                        leading: Text('−${s.amount}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: AppColors.gold,
                                fontSize: 16)),
                        trailing: open &&
                                (session.canManageFairs || s.recordedBy == me)
                            ? TextButton(
                                onPressed: () => _cancel(s),
                                child: const Text(AppStrings.cancel),
                              )
                            : null,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
