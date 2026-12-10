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
import 'fair_days.dart';

/// A new معرض, or editing one: its name, the Saturday it is held on, and the
/// period whose طايو counts. The server refuses a Saturday another معرض has and
/// a period that overlaps another's.
class FairFormScreen extends StatefulWidget {
  const FairFormScreen({super.key, this.fair, this.after, this.today});

  final TayioFair? fair;

  /// The last day another معرض counts: a new one's period starts after it.
  final DateTime? after;
  final DateTime? today;

  @override
  State<FairFormScreen> createState() => _FairFormScreenState();
}

class _FairFormScreenState extends State<FairFormScreen> {
  static const _repo = TayioFairRepository();

  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.fair?.name ?? '');
  late DateTime _day;
  late DateTime _from;
  late DateTime _to;
  bool _dirty = false;
  bool _reversed = false;

  DateTime get _today => widget.today ?? DateTime.now();

  /// A new معرض: the period starts after the last counted day (or with the
  /// year), and it is held on the first Saturday from then on, today at the
  /// earliest.
  @override
  void initState() {
    super.initState();
    final fair = widget.fair;
    if (fair != null) {
      _day = fair.dayToShow(_today);
      _from = fair.startsOn;
      _to = fair.endsOn;
      return;
    }
    final after = widget.after;
    final from = after != null
        ? DateTime(after.year, after.month, after.day + 1)
        : context.read<SessionController>().currentYear?.startDate ??
            DateTime(_today.year, _today.month, _today.day);
    _from = from;
    _day = AppDateUtils.nextSaturday(from.isAfter(_today) ? from : _today);
    _to = _day;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final picked = await pickFairSaturday(
      context,
      today: _today,
      year: context.read<SessionController>().currentYear,
      initial: _day,
    );
    if (picked == null) return;
    setState(() {
      _dirty = true;
      // A period that ended on the معرض's day follows it.
      if (_to == _day) _to = picked;
      _day = picked;
      _reversed = false;
    });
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
        openDays: [
          // The days it was already held on stay.
          for (final d in widget.fair?.openDays ?? const <DateTime>[])
            if (d != widget.fair!.dayToShow(_today)) d,
          _day,
        ],
      );
    });
    if (ok && mounted) Navigator.of(context).pop(saved);
  }

  Widget _date(String label, String value, VoidCallback onTap,
          {IconData icon = Icons.calendar_today_outlined}) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: const TextStyle(fontSize: 15)),
          ),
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
                _date(AppStrings.fairDay, AppDateUtils.formatDayDate(_day),
                    _pickDay,
                    icon: Icons.event_available_rounded),
                const SizedBox(height: 20),
                const Text(AppStrings.fairPeriod,
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _date(
                          AppStrings.fairFrom,
                          AppDateUtils.formatDate(_from),
                          () => _pick(from: true)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _date(
                          AppStrings.fairTo,
                          AppDateUtils.formatDate(_to),
                          () => _pick(from: false)),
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
