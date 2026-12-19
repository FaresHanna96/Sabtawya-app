import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/ui.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';

/// «تعديل» and «إلغاء» on a recorded use: while its معرض ([fair]) is open, for
/// whoever recorded it or a manager. The server checks the same.
bool canChangeSpend(
  SessionController session,
  TayioFair? fair,
  FairSpend spend,
  DateTime today,
) =>
    fair != null &&
    fair.id == spend.fairId &&
    fair.statusOn(today) == FairStatus.open &&
    (session.canManageFairs || spend.recordedBy == session.profile?.id);

/// The line under a use: who recorded it, when, and «اتعدّل · name» once changed.
String spendLine(FairSpend s, String date) => [
      if (s.recorderName.isNotEmpty) s.recorderName,
      date,
      if (s.edited) AppStrings.fairEdited(s.editorName),
    ].join(' · ');

/// Asks for a new amount and saves it. [max] is the most it can be (what the
/// child has with this use given back), when known. Returns the saved amount,
/// or null when nothing changed.
Future<int?> showEditSpend(BuildContext context, FairSpend spend, {int? max}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _EditSpendDialog(spend: spend, max: max),
    );

/// Asks first, then takes the use away. True once it is gone.
Future<bool> undoSpend(BuildContext context, FairSpend spend) async {
  final yes = await Ui.confirm(context,
      title: '${spend.childName} · −${spend.amount}',
      message: AppStrings.fairCancelSpend,
      confirmLabel: AppStrings.fairUndoConfirm,
      cancelLabel: AppStrings.fairBack,
      destructive: true);
  if (!yes || !context.mounted) return false;
  return Ui.runGuarded(
      context, () => const TayioFairRepository().cancelSpend(spend.id),
      successMessage: AppStrings.fairUndoSaved);
}

/// The two buttons beside a use.
class SpendActions extends StatelessWidget {
  const SpendActions({super.key, required this.onEdit, required this.onUndo});

  final VoidCallback onEdit;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    const dense = VisualDensity(horizontal: -3, vertical: -3);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          style: TextButton.styleFrom(visualDensity: dense),
          onPressed: onEdit,
          child: const Text(AppStrings.fairEditSpend),
        ),
        TextButton(
          style: TextButton.styleFrom(
              visualDensity: dense, foregroundColor: AppColors.danger),
          onPressed: onUndo,
          child: const Text(AppStrings.fairUndoSpend),
        ),
      ],
    );
  }
}

class _EditSpendDialog extends StatefulWidget {
  const _EditSpendDialog({required this.spend, this.max});

  final FairSpend spend;
  final int? max;

  @override
  State<_EditSpendDialog> createState() => _EditSpendDialogState();
}

class _EditSpendDialogState extends State<_EditSpendDialog> {
  late final _amount = TextEditingController(text: '${widget.spend.amount}');
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int get _value => int.tryParse(_amount.text) ?? 0;

  bool get _over => widget.max != null && _value > widget.max!;

  Future<void> _save() async {
    final value = _value;
    if (value == widget.spend.amount) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await const TayioFairRepository().updateSpend(widget.spend.id, value);
      if (!mounted) return;
      context.read<SessionController>().markChanged();
      Ui.success(context, AppStrings.fairEditSaved);
      Navigator.of(context).pop(value);
    } catch (e) {
      // The error stays in the dialog: one at the bottom of the page is behind it.
      if (mounted) {
        setState(() {
          _saving = false;
          _error = AppFailure.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.spend;
    final value = _value;
    final canSave = value > 0 && !_over && !_saving;
    final hint = [
      AppStrings.fairEditWas(s.amount),
      if (widget.max != null) AppStrings.fairEditMax(widget.max!),
    ].join(' · ');
    return AlertDialog(
      title: Text(AppStrings.fairEditSpendTitle(s.childName),
          style: const TextStyle(fontSize: 17)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(AppStrings.fairAmountLabel,
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            autofocus: true,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: _over ? AppColors.danger : AppColors.navy),
            onSubmitted: (_) => canSave ? _save() : null,
          ),
          const SizedBox(height: 8),
          Text(
            _over ? AppStrings.fairOnlyHas(widget.max!) : hint,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _over ? AppColors.danger : AppColors.muted),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.danger)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text(AppStrings.fairBack),
        ),
        FilledButton(
          onPressed: canSave ? _save : null,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5))
              : const Text(AppStrings.save),
        ),
      ],
    );
  }
}
