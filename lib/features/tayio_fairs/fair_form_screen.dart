import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/date_picker.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';

/// A new معرض, or editing one: a name and its range. The server refuses a
/// range that overlaps another معرض or leaves a recorded spend outside.
class FairFormScreen extends StatefulWidget {
  const FairFormScreen({super.key, this.fair});

  final TayioFair? fair;

  @override
  State<FairFormScreen> createState() => _FairFormScreenState();
}

class _FairFormScreenState extends State<FairFormScreen> {
  static const _repo = TayioFairRepository();

  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.fair?.name ?? '');
  late DateTime _from = widget.fair?.startsOn ?? _dayOf(DateTime.now());
  late DateTime _to = widget.fair?.endsOn ??
      _dayOf(DateTime.now()).add(const Duration(days: 7));
  bool _dirty = false;
  bool _reversed = false;

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool from}) async {
    final year = context.read<SessionController>().currentYear;
    final first = year?.startDate ?? DateTime(2020);
    final last = year?.endDate ?? DateTime.now().add(const Duration(days: 365));
    final now = from ? _from : _to;
    final picked = await pickDate(
      context: context,
      initialDate: now.isBefore(first)
          ? first
          : now.isAfter(last)
              ? last
              : now,
      firstDate: first,
      lastDate: last,
      helpText: from ? AppStrings.fairFrom : AppStrings.fairTo,
    );
    if (picked == null) return;
    setState(() {
      _dirty = true;
      if (from) {
        _from = picked;
      } else {
        _to = picked;
      }
      _reversed = false;
    });
  }

  Future<void> _save() async {
    final nameOk = _formKey.currentState?.validate() ?? false;
    setState(() => _reversed = _from.isAfter(_to));
    if (!nameOk || _reversed) return;
    FocusScope.of(context).unfocus();

    final yearId = widget.fair?.yearId ??
        context.read<SessionController>().currentYear?.id ??
        '';
    TayioFair? saved;
    final ok = await Ui.runGuarded(context, () async {
      saved = await _repo.saveFair(
        id: widget.fair?.id,
        yearId: yearId,
        name: _name.text,
        startsOn: _from,
        endsOn: _to,
      );
    });
    if (ok && mounted) Navigator.of(context).pop(saved);
  }

  Widget _date(String label, DateTime value, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.calendar_today_outlined),
          ),
          child: Text(AppDateUtils.formatDate(value),
              style: const TextStyle(fontSize: 15)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return UnsavedChangesGuard(
      dirty: _dirty,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
              widget.fair == null ? AppStrings.fairNew : AppStrings.fairEdit),
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            onChanged: () {
              if (!_dirty) setState(() => _dirty = true);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: AppStrings.fairName,
                    prefixIcon: Icon(Icons.redeem_rounded),
                  ),
                  validator: (v) => (v?.trim().isEmpty ?? true)
                      ? AppStrings.fairNameRequired
                      : null,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _date(
                          AppStrings.fairFrom, _from, () => _pick(from: true)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _date(
                          AppStrings.fairTo, _to, () => _pick(from: false)),
                    ),
                  ],
                ),
                if (_reversed)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(AppStrings.fairRangeReversed,
                        style: TextStyle(color: AppColors.danger)),
                  ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.goldTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(AppStrings.fairFormNote,
                      style: TextStyle(fontSize: 13, height: 1.5)),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _save,
                  child: const Text(AppStrings.save),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
