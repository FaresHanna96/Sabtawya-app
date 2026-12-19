import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/tayio_fair.dart';
import '../../state/session_controller.dart';
import 'spend_actions.dart';

/// «مين استخدم كام»: every spend at [fair], with «تعديل» and «إلغاء» on the ones
/// the reader may change (their own, or all for a manager) while the معرض is
/// open. [available] is «معاه» for each child here, to tell how far a use can
/// be raised.
Future<void> showSpendsSheet(
  BuildContext context,
  TayioFair fair,
  List<FairSpend> spends, {
  Map<String, int> available = const {},
  DateTime? today,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SpendsSheet(
      fair: fair,
      spends: spends,
      available: available,
      today: today ?? DateTime.now(),
    ),
  );
}

class SpendsSheet extends StatefulWidget {
  const SpendsSheet({
    super.key,
    required this.fair,
    required this.spends,
    required this.today,
    this.available = const {},
  });

  final TayioFair fair;
  final List<FairSpend> spends;
  final Map<String, int> available;
  final DateTime today;

  @override
  State<SpendsSheet> createState() => _SpendsSheetState();
}

class _SpendsSheetState extends State<SpendsSheet> {
  late final List<FairSpend> _spends = [...widget.spends];
  late final Map<String, int> _available = {...widget.available};

  Future<void> _edit(FairSpend s) async {
    final has = _available[s.childId];
    final amount =
        await showEditSpend(context, s, max: has == null ? null : has + s.amount);
    if (amount == null || !mounted) return;
    final me = context.read<SessionController>().profile?.fullName ?? '';
    setState(() {
      final i = _spends.indexOf(s);
      if (i >= 0) _spends[i] = s.editedTo(amount, editor: me);
      if (has != null) _available[s.childId] = has + s.amount - amount;
    });
  }

  Future<void> _undo(FairSpend s) async {
    if (!await undoSpend(context, s) || !mounted) return;
    setState(() {
      _spends.remove(s);
      final has = _available[s.childId];
      if (has != null) _available[s.childId] = has + s.amount;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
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
                '${AppStrings.fairSpendLogTitle} (${_spends.length})',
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
                        subtitle: Text(spendLine(
                            s, AppDateUtils.formatDate(s.createdAt))),
                        leading: Text('−${s.amount}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: AppColors.gold,
                                fontSize: 16)),
                        trailing: canChangeSpend(
                                session, widget.fair, s, widget.today)
                            ? SpendActions(
                                onEdit: () => _edit(s),
                                onUndo: () => _undo(s),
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
