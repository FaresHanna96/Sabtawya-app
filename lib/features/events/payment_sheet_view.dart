import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/event.dart';
import 'payment_status.dart';

/// What one child's sheet shows: who and where they stand, the money, what can
/// be done next, and the payments taken so far.
class PaymentSheetView extends StatelessWidget {
  const PaymentSheetView({
    super.key,
    required this.balance,
    required this.payments,
    required this.reserved,
    required this.canDelete,
    required this.onAdd,
    required this.onToggleReservation,
    required this.onDelete,
    this.loading = false,
    this.error,
  });

  final ChildEventBalance balance;

  /// Null until they have been read.
  final List<EventPayment>? payments;

  /// Booked without paying.
  final bool reserved;
  final bool loading;
  final String? error;
  final bool Function(EventPayment) canDelete;
  final VoidCallback onAdd;
  final VoidCallback onToggleReservation;
  final ValueChanged<EventPayment> onDelete;

  static String _money(double v) => v.toStringAsFixed(0);

  @override
  Widget build(BuildContext context) {
    // The payments just read are newer than the list's line.
    final paid =
        payments?.fold<double>(0, (s, p) => s + p.amount) ?? balance.totalPaid;
    final left = (balance.cost - paid).clamp(0.0, double.infinity);
    final done = left <= 0 && (paid > 0 || reserved);
    final (status, state) = done
        ? (AppStrings.paidInFull, PayState.paid)
        : paid > 0
            ? (AppStrings.partialPay, PayState.partial)
            : reserved
                ? (AppStrings.bookedNoPay, PayState.booked)
                : (AppStrings.tripNotBooked, PayState.notBooked);
    // Booking without money is only for someone who has paid nothing.
    final canBook = !loading && paid == 0;
    final media = MediaQuery.of(context);
    // A free activity is booking only: no price, payments or cheer.
    final free = balance.cost <= 0;
    final (shownStatus, shownState) = !free
        ? (status, state)
        : reserved || paid > 0
            ? (AppStrings.freeBookedPill, PayState.paid)
            : (AppStrings.tripNotBooked, PayState.notBooked);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
        child: SingleChildScrollView(
          padding:
              EdgeInsets.fromLTRB(16, 10, 16, 16 + media.viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _header(shownStatus, shownState),
              if (done && !free) ...[
                const SizedBox(height: 12),
                const _Cheer(),
              ],
              const SizedBox(height: 14),
              if (!free) ...[
                _money3(paid, left),
                const SizedBox(height: 14),
              ],
              if (left > 0)
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(AppStrings.addPayment),
                ),
              if (canBook) ...[
                const SizedBox(height: 8),
                reserved
                    ? TextButton.icon(
                        onPressed: onToggleReservation,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          minimumSize: const Size.fromHeight(46),
                        ),
                        icon: const Icon(Icons.event_busy_outlined, size: 20),
                        label: const Text(AppStrings.cancelReservation),
                      )
                    : OutlinedButton.icon(
                        onPressed: onToggleReservation,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.navy,
                          minimumSize: const Size.fromHeight(46),
                          side: BorderSide(
                            color: AppColors.navy.withValues(alpha: 0.3),
                          ),
                        ),
                        icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                        label: Text(free
                            ? AppStrings.bookAction
                            : AppStrings.reserveWithoutPay),
                      ),
              ],
              const SizedBox(height: 18),
              // Old payments still show if the price was dropped to free.
              if (!free || (payments?.isNotEmpty ?? false)) ..._history(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(String status, PayState state) {
    return Row(
      children: [
        StatusAvatar(name: balance.childName, state: state, radius: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                balance.childName,
                style: const TextStyle(
                  fontSize: 17,
                  height: 1.35,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              StatusPill(state: state, text: status, fontSize: 12.5),
            ],
          ),
        ),
      ],
    );
  }

  /// The price, what is paid and what is left, each in its own soft tile,
  /// over a bar.
  Widget _money3(double paid, double left) {
    Widget tile(
      String label,
      double value,
      Color ink,
      Color background,
      IconData icon,
    ) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Icon(icon, size: 18, color: ink),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _money(value),
                    style: TextStyle(
                      fontSize: 20,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
        );
    final share =
        balance.cost > 0 ? (paid / balance.cost).clamp(0.0, 1.0) : 0.0;
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tile(AppStrings.eventPrice, balance.cost, AppColors.navy,
                AppColors.navyTint, Icons.confirmation_number_rounded),
            const SizedBox(width: 8),
            tile(AppStrings.totalPaid, paid, AppColors.success,
                AppColors.successTint, Icons.savings_rounded),
            const SizedBox(width: 8),
            left > 0
                ? tile(AppStrings.remaining, left, AppColors.warningText,
                    AppColors.goldTint, Icons.hourglass_bottom_rounded)
                : tile(AppStrings.remaining, left, AppColors.success,
                    AppColors.successTint, Icons.check_circle_rounded),
          ],
        ),
        const SizedBox(height: 10),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: share),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 8,
              color: left > 0 ? AppColors.olive : AppColors.success,
              backgroundColor: AppColors.navy.withValues(alpha: 0.08),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _history() {
    if (loading) {
      return const [
        Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (error != null) {
      return [Text(error!, textAlign: TextAlign.center)];
    }
    final list = payments ?? const <EventPayment>[];
    if (list.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Column(
            children: [
              Icon(Icons.receipt_long_rounded,
                  size: 34, color: AppColors.navyLight),
              SizedBox(height: 6),
              Text(
                AppStrings.noPayments,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ];
    }
    return [
      Row(
        children: [
          const Icon(Icons.receipt_long_rounded,
              size: 18, color: AppColors.navy),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              AppStrings.paymentsCount(list.length),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      for (final (i, p) in list.indexed)
        _paymentLine(p, last: i == list.length - 1),
    ];
  }

  /// One payment on a timeline: its method's icon on the line, then the
  /// amount, method, date and note.
  Widget _paymentLine(EventPayment p, {required bool last}) {
    final notes = p.notes?.trim() ?? '';
    final method =
        p.isTayo ? AppStrings.paymentMethodTayo : AppStrings.paymentMethodCash;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: AppColors.successTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    p.isTayo
                        ? Icons.account_balance_wallet_rounded
                        : Icons.payments_rounded,
                    size: 18,
                    color: AppColors.success,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: AppColors.success.withValues(alpha: 0.2),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${_money(p.amount)} ج.م',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: AppColors.navyTint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          method,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    AppDateUtils.formatDate(p.paidAt),
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  if (notes.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        notes,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (canDelete(p))
            Align(
              alignment: Alignment.topCenter,
              child: IconButton(
                tooltip: AppStrings.delete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.danger,
                  size: 20,
                ),
                onPressed: () => onDelete(p),
              ),
            ),
        ],
      ),
    );
  }
}

/// A warm word when the whole price is in; it pops in.
class _Cheer extends StatelessWidget {
  const _Cheer();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.85, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.successTint, AppColors.oliveTint],
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Row(
          children: [
            Icon(Icons.celebration_rounded, color: AppColors.success),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                AppStrings.allPaidCheer,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.success,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
