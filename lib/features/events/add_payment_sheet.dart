import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';

/// What [AddPaymentSheet] returns.
typedef NewPayment = ({double amount, String method, String notes});

/// Asks for a payment's amount, method and optional note, from the bottom of
/// the screen. Null when closed without saving.
Future<NewPayment?> showAddPaymentSheet(
  BuildContext context, {
  required double maxAmount,
  String? childName,
}) =>
    showModalBottomSheet<NewPayment>(
      context: context,
      isScrollControlled: true,
      // Over the bottom bar, so the save button is never hidden.
      useRootNavigator: true,
      useSafeArea: true,
      builder: (_) => AddPaymentSheet(
        maxAmount: maxAmount,
        childName: childName,
      ),
    );

/// The amount (with one-tap amounts: everything left, or half), cash or
/// kitty, and a note.
class AddPaymentSheet extends StatefulWidget {
  const AddPaymentSheet({
    super.key,
    required this.maxAmount,
    this.childName,
  });

  final double maxAmount;

  /// Said under the title.
  final String? childName;

  @override
  State<AddPaymentSheet> createState() => _AddPaymentSheetState();
}

class _AddPaymentSheetState extends State<AddPaymentSheet> {
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  String _method = 'cash';

  static String _money(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _fill(double amount) {
    Haptics.select();
    final text = _money(amount);
    _amountController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    Navigator.of(context).pop<NewPayment>((
      amount: amount,
      method: _method,
      notes: _notesController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final max = widget.maxAmount;
    final typed = double.tryParse(_amountController.text.trim());
    // One-tap amounts: everything left, and half of it when that is a round
    // sum worth offering.
    final half = (max / 2).floorToDouble();
    final quick = <(String, double)>[
      if (max > 0) (AppStrings.payAllLeft(_money(max)), max),
      if (half >= 10 && half < max) (AppStrings.payHalf(_money(half)), half),
    ];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
        child: Padding(
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                  child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Form(
                  key: _formKey,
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
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: AppColors.oliveTint,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.savings_rounded,
                              color: AppColors.oliveText,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  AppStrings.addPayment,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.navy,
                                  ),
                                ),
                                if (widget.childName != null)
                                  Text(
                                    widget.childName!,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _amountController,
                        autofocus: true,
                        textAlign: TextAlign.center,
                        onChanged: (_) => setState(() {}),
                        onFieldSubmitted: (_) => _save(),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^\d+\.?\d{0,2}')),
                        ],
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                        decoration: InputDecoration(
                          labelText: AppStrings.paymentAmount,
                          hintText: '0',
                          suffixText: 'ج.م',
                          suffixStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                          helperText: AppStrings.leftOnThem(_money(max)),
                        ),
                        validator: (v) {
                          final n = double.tryParse(v?.trim() ?? '');
                          if (n == null) {
                            return AppStrings.paymentAmountRequired;
                          }
                          if (n <= 0) return AppStrings.paymentAmountInvalid;
                          if (n > max) return AppStrings.paymentAmountExceeds;
                          return null;
                        },
                      ),
                      if (quick.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (label, amount) in quick)
                              ChoiceChip(
                                label: Text(label),
                                selected: typed == amount,
                                showCheckmark: false,
                                avatar: Icon(
                                  Icons.bolt_rounded,
                                  size: 16,
                                  color: typed == amount
                                      ? Colors.white
                                      : AppColors.oliveText,
                                ),
                                labelStyle: TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  fontWeight: FontWeight.w700,
                                  color: typed == amount
                                      ? Colors.white
                                      : AppColors.oliveText,
                                ),
                                backgroundColor: AppColors.oliveTint,
                                selectedColor: AppColors.olive,
                                side: BorderSide.none,
                                shape: const StadiumBorder(),
                                onSelected: (_) => _fill(amount),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 18),
                      const Text(
                        AppStrings.paymentMethodLabel,
                        style: TextStyle(fontSize: 13, color: AppColors.muted),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _MethodCard(
                              icon: Icons.payments_rounded,
                              label: AppStrings.paymentMethodCash,
                              selected: _method == 'cash',
                              onTap: () => setState(() => _method = 'cash'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _MethodCard(
                              icon: Icons.account_balance_wallet_rounded,
                              label: AppStrings.paymentMethodTayo,
                              selected: _method == 'tayo',
                              onTap: () => setState(() => _method = 'tayo'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _notesController,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: AppStrings.paymentNotes,
                          prefixIcon: Icon(Icons.edit_note_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
              // Outside the scrolling part, so a short screen (zoomed in, or
              // with the keyboard open) never pushes it out of sight.
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text(AppStrings.save),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cash or kitty: a card with an icon that fills when chosen.
class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const color = AppColors.navy;
    final ink = selected ? Colors.white : color;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? color : AppColors.navyTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? color : color.withValues(alpha: 0.12),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Haptics.select();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : icon,
                  size: 20,
                  color: ink,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
