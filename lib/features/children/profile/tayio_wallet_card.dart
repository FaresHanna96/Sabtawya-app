import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_date_utils.dart';
import '../../../data/models/tayio_fair.dart';
import '../../../data/repositories/tayio_fair_repository.dart';
import '../../../state/session_controller.dart';
import '../../tayio_fairs/record_spend_sheet.dart';
import '../../tayio_fairs/spend_actions.dart';

/// A child's wallet (null in a year with no معرض), its spends, and the open
/// معرض (if any).
typedef WalletInfo = (Wallet?, List<FairSpend>, TayioFair?);

/// «محفظة الطايو» on a child's page: earned in the معارض periods, spent,
/// what they can spend now, each spend, and recording one while a معرض is open.
/// Nothing in a year with no معرض.
class TayioWalletCard extends StatefulWidget {
  const TayioWalletCard({
    super.key,
    required this.childId,
    required this.classId,
    this.active = true,
    this.load,
    this.today,
  });

  final String childId;
  final String classId;

  /// A stopped child isn't on the معرض's list, so nothing to record.
  final bool active;
  final Future<WalletInfo> Function()? load;
  final DateTime? today;

  @override
  State<TayioWalletCard> createState() => _TayioWalletCardState();
}

class _TayioWalletCardState extends State<TayioWalletCard> {
  WalletInfo? _info;

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<WalletInfo> _default() async {
    final yearId = context.read<SessionController>().currentYear?.id;
    if (yearId == null) return (null, const <FairSpend>[], null);
    const repo = TayioFairRepository();
    final (wallet, spends, fairs) = await (
      repo.wallet(yearId: yearId, childId: widget.childId),
      repo.childSpends(widget.childId, yearId: yearId),
      repo.listFairs(yearId: yearId),
    ).wait;
    TayioFair? open;
    for (final f in fairs) {
      if (f.statusOn(_today) == FairStatus.open) open = f;
    }
    return (wallet, spends, open);
  }

  Future<void> _fetch() async {
    try {
      final info = await (widget.load ?? _default)();
      if (mounted) setState(() => _info = info);
    } catch (_) {
      // The rest of the page stands without it.
    }
  }

  Widget _figure(String value, String label, {Color? color}) => Expanded(
        child: Column(
          children: [
            Text(value,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: color ?? AppColors.navy)),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null) return const SizedBox.shrink();
    final (wallet, spends, open) = info;
    if (wallet == null) return const SizedBox.shrink();
    final session = context.watch<SessionController>();
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('🪙 ${AppStrings.walletTitle}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Row(
              children: [
                _figure('${wallet.earned}', AppStrings.walletEarned),
                _figure('${wallet.spent}', AppStrings.walletSpent),
                _figure('${wallet.available}', AppStrings.walletAvailable,
                    color: AppColors.gold),
              ],
            ),
            if (spends.isNotEmpty) ...[
              const Divider(height: 20),
              for (final s in spends)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.fairName} · '
                          '${spendLine(s, AppDateUtils.formatDate(s.createdAt))}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      if (canChangeSpend(session, open, s, _today))
                        SpendActions(
                          onEdit: () async {
                            final saved = await showEditSpend(context, s,
                                max: wallet.available + s.amount);
                            if (saved != null) await _fetch();
                          },
                          onUndo: () async {
                            if (await undoSpend(context, s)) await _fetch();
                          },
                        ),
                      Text('−${s.amount}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.gold)),
                    ],
                  ),
                ),
            ],
            if (open != null &&
                widget.active &&
                session.canRecordFair(widget.classId)) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () async {
                  await showRecordSpend(context, open,
                      childId: widget.childId, fromProfile: true);
                  await _fetch();
                },
                child: Text(AppStrings.walletRecordIn(open.name)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
