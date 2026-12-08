import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/widgets/unsaved_changes_guard.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../data/models/event.dart';
import '../../data/repositories/event_repository.dart';
import '../../core/widgets/date_picker.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import 'event_look.dart';

class EventFormScreen extends StatefulWidget {
  const EventFormScreen({super.key, this.event});

  final Event? event;

  bool get isEdit => event != null;

  @override
  State<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends State<EventFormScreen> {
  /// Something was changed and not saved yet: leaving asks first.
  bool _dirty = false;

  static const _repository = EventRepository();

  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.event?.title ?? '');
  late final _description =
      TextEditingController(text: widget.event?.description ?? '');
  late final _cost = TextEditingController(
    text: widget.event != null
        ? widget.event!.cost.toStringAsFixed(
            widget.event!.cost == widget.event!.cost.truncateToDouble() ? 0 : 2)
        : '',
  );

  late final _place = TextEditingController(text: widget.event?.place ?? '');
  late final _mapUrl = TextEditingController(text: widget.event?.mapUrl ?? '');
  late final _capacity =
      TextEditingController(text: widget.event?.capacity?.toString() ?? '');

  late DateTime _eventDate = widget.event?.eventDate ?? DateTime.now();
  late DateTime? _deadline = widget.event?.paymentDeadline;

  /// Cost 0: the deadline field hides and none is saved.
  bool get _free => (double.tryParse(_cost.text.trim()) ?? -1) == 0;
  late EventKind _kind = widget.event?.kind ?? EventKind.trip;
  late String? _meet = widget.event?.meetTime;
  late String? _return = widget.event?.returnTime;
  late DateTime? _returnDate = widget.event?.returnDate;

  /// «هيحتاج أتوبيسات»; follows the kind until changed by hand.
  late bool _buses = widget.event?.needsBuses ?? Event.defaultNeedsBuses(_kind);
  bool _busesTouched = false;

  /// «تفاصيل أكتر»: the map, seats, payment deadline and description.
  /// Open from the start when any of them is already filled in.
  late bool _more = widget.event != null &&
      ((widget.event!.mapUrl ?? '').isNotEmpty ||
          widget.event!.capacity != null ||
          widget.event!.paymentDeadline != null ||
          (widget.event!.description ?? '').isNotEmpty);

  /// Only a conference can come back on a later day.
  bool get _canStayOver => _kind == EventKind.conference;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _cost.dispose();
    _place.dispose();
    _mapUrl.dispose();
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool meet) async {
    final now = meet ? _meet : _return;
    final parts = (now ?? (meet ? '07:00' : '18:00')).split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      helpText: meet ? AppStrings.eventMeetLabel : AppStrings.eventReturnLabel,
    );
    if (picked == null) return;
    final v = '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      _dirty = true;
      if (meet) {
        _meet = v;
      } else {
        _return = v;
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await pickDate(
      context: context,
      initialDate: _eventDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      helpText: AppStrings.eventDateLabel,
    );
    if (picked != null) {
      setState(() {
        _dirty = true;
        _eventDate = picked;
        // A return day before the new start no longer makes sense.
        if (_returnDate != null && !_returnDate!.isAfter(picked)) {
          _returnDate = null;
        }
      });
    }
  }

  Future<void> _pickReturnDate() async {
    final first = _eventDate.add(const Duration(days: 1));
    final picked = await pickDate(
      context: context,
      initialDate: _returnDate ?? first,
      firstDate: first,
      lastDate: _eventDate.add(const Duration(days: 30)),
      helpText: AppStrings.eventReturnDayLabel,
    );
    if (picked != null) {
      setState(() {
        _dirty = true;
        _returnDate = picked;
      });
    }
  }

  Future<void> _pickDeadline() async {
    final picked = await pickDate(
      context: context,
      initialDate: _deadline ?? _eventDate,
      firstDate: DateTime(2020),
      lastDate: _eventDate,
      helpText: AppStrings.paymentDeadline,
    );
    if (picked != null) {
      setState(() {
        _dirty = true;
        _deadline = picked;
      });
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      // A bad value may sit in the folded extras: show it.
      if (!_more) setState(() => _more = true);
      return;
    }
    FocusScope.of(context).unfocus();

    final title = _title.text.trim();
    final description = _description.text.trim();
    final cost = double.tryParse(_cost.text.trim()) ?? 0;
    final details = EventDetails(
      kind: _kind,
      place: _place.text,
      mapUrl: _mapUrl.text,
      meetTime: _meet,
      returnTime: _return,
      returnDate: _canStayOver ? _returnDate : null,
      capacity: int.tryParse(_capacity.text.trim()),
      needsBuses: _buses,
    );

    final saved = await Ui.runGuarded(
      context,
      () async {
        if (widget.isEdit) {
          await _repository.updateEvent(
            widget.event!.id,
            title: title,
            eventDate: _eventDate,
            cost: cost,
            description: description,
            paymentDeadline: cost <= 0 ? null : _deadline,
            clearPaymentDeadline: cost <= 0 || _deadline == null,
            details: details,
          );
        } else {
          await _repository.createEvent(
            title: title,
            eventDate: _eventDate,
            cost: cost,
            description: description.isEmpty ? null : description,
            paymentDeadline: cost <= 0 ? null : _deadline,
            kind: details.kind,
            place: details.place,
            mapUrl: details.mapUrl,
            meetTime: details.meetTime,
            returnTime: details.returnTime,
            returnDate: details.returnDate,
            capacity: details.capacity,
            needsBuses: details.needsBuses,
          );
        }
      },
    );

    if (saved && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return UnsavedChangesGuard(
      dirty: _dirty,
      child: Scaffold(
        appBar: AppBar(
          title:
              Text(widget.isEdit ? AppStrings.editEvent : AppStrings.addEvent),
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
                const _SectionLabel(AppStrings.eventKindLabel),
                _KindPicker(
                  value: _kind,
                  onChanged: (k) => setState(() {
                    _dirty = true;
                    _kind = k;
                    if (!_busesTouched && !widget.isEdit) {
                      _buses = Event.defaultNeedsBuses(k);
                    }
                  }),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  key: const Key('needs-buses'),
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.directions_bus_rounded),
                  title: const Text(AppStrings.eventNeedsBuses,
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text(AppStrings.eventNeedsBusesHint),
                  value: _buses,
                  onChanged: (v) => setState(() {
                    _dirty = true;
                    _busesTouched = true;
                    _buses = v;
                  }),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: AppStrings.eventTitleLabel,
                    prefixIcon: Icon(Icons.event_outlined),
                  ),
                  validator: (v) => (v?.trim().isEmpty ?? true)
                      ? AppStrings.eventTitleRequired
                      : null,
                ),
                const SizedBox(height: 16),
                // Going: the day and when to meet, side by side.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _DateField(
                        key: const Key('event-date'),
                        label: AppStrings.eventDateLabel,
                        icon: Icons.calendar_today_outlined,
                        text: AppDateUtils.formatDate(_eventDate),
                        onPick: _pickDate,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _TimeField(
                        key: const Key('event-meet'),
                        label: AppStrings.eventMeet,
                        icon: Icons.schedule_outlined,
                        value: _meet,
                        onPick: () => _pickTime(true),
                        onClear: () => setState(() {
                          _dirty = true;
                          _meet = null;
                        }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Coming back: the day (a conference can stay over) and the
                // time, side by side.
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_canStayOver) ...[
                        Expanded(
                          flex: 3,
                          child: _DateField(
                            key: const Key('event-return-day'),
                            label: AppStrings.eventReturnDayLabel,
                            icon: Icons.event_available_outlined,
                            text: _returnDate == null
                                ? AppStrings.eventSameDay
                                : AppDateUtils.formatDate(_returnDate!),
                            muted: _returnDate == null,
                            helper: _returnDate == null
                                ? AppStrings.eventReturnDayHint
                                : AppStrings.eventLasts(
                                    AppStrings.eventDaysCount(_returnDate!
                                            .difference(_eventDate)
                                            .inDays +
                                        1)),
                            onPick: _pickReturnDate,
                            onClear: _returnDate == null
                                ? null
                                : () => setState(() {
                                      _dirty = true;
                                      _returnDate = null;
                                    }),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 2,
                        child: _TimeField(
                          key: const Key('event-return'),
                          label: AppStrings.eventReturn,
                          icon: Icons.home_outlined,
                          value: _return,
                          onPick: () => _pickTime(false),
                          onClear: () => setState(() {
                            _dirty = true;
                            _return = null;
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('event-place'),
                  controller: _place,
                  decoration: const InputDecoration(
                    labelText: AppStrings.eventPlaceLabel,
                    hintText: AppStrings.eventPlaceHint,
                    prefixIcon: Icon(Icons.place_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('event-cost'),
                  controller: _cost,
                  // Free or not decides whether the deadline is asked.
                  onChanged: (_) => setState(() {}),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+\.?\d{0,2}')),
                  ],
                  decoration: const InputDecoration(
                    labelText: AppStrings.eventCost,
                    helperText: AppStrings.eventCostFreeHint,
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                  // Free (0) is fine; the field takes no minus sign.
                  validator: (v) => double.tryParse(v?.trim() ?? '') == null
                      ? AppStrings.eventCostRequired
                      : null,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const Key('event-more'),
                    onPressed: () => setState(() => _more = !_more),
                    icon: Icon(_more
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded),
                    label: Text(_more
                        ? AppStrings.eventLessDetails
                        : AppStrings.eventMoreDetails),
                  ),
                ),
                // Folded, the fields stay (offstage), so their checks run.
                Visibility(
                  visible: _more,
                  maintainState: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('event-map'),
                        controller: _mapUrl,
                        keyboardType: TextInputType.url,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: AppStrings.eventMapLabel,
                          hintText: AppStrings.eventMapHint,
                          prefixIcon: Icon(Icons.map_outlined),
                        ),
                        validator: (v) {
                          final t = v?.trim() ?? '';
                          if (t.isEmpty) return null;
                          return t.startsWith('http')
                              ? null
                              : AppStrings.eventMapInvalid;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('event-capacity'),
                        controller: _capacity,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        decoration: const InputDecoration(
                          labelText: AppStrings.eventCapacityLabel,
                          helperText: AppStrings.eventCapacityHint,
                          prefixIcon: Icon(Icons.event_seat_outlined),
                        ),
                        validator: (v) {
                          final t = v?.trim() ?? '';
                          if (t.isEmpty) return null;
                          final n = int.tryParse(t);
                          return n == null || n <= 0
                              ? AppStrings.eventCapacityInvalid
                              : null;
                        },
                      ),
                      const SizedBox(height: 16),
                      // A free activity collects nothing: no deadline.
                      if (!_free) ...[
                        InkWell(
                          key: const Key('payment-deadline'),
                          onTap: _pickDeadline,
                          borderRadius: BorderRadius.circular(12),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: AppStrings.paymentDeadline,
                              helperText: AppStrings.paymentDeadlineHint,
                              prefixIcon: const Icon(Icons.event_busy_outlined),
                              suffixIcon: _deadline == null
                                  ? const Icon(Icons.edit_calendar_outlined,
                                      size: 20)
                                  : IconButton(
                                      tooltip: AppStrings.delete,
                                      icon: const Icon(Icons.close, size: 20),
                                      onPressed: () => setState(() {
                                        _dirty = true;
                                        _deadline = null;
                                      }),
                                    ),
                            ),
                            child: Text(
                              _deadline == null
                                  ? '—'
                                  : AppDateUtils.formatDate(_deadline!),
                              style: const TextStyle(fontSize: 15),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('event-description'),
                        controller: _description,
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: AppStrings.eventDescription,
                          prefixIcon: Icon(Icons.notes_outlined),
                          alignLabelWithHint: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(widget.isEdit
                      ? AppStrings.eventSaveEdit
                      : AppStrings.eventSaveNew),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.navy)),
      );
}

/// Four big cards: رحلة / نشاط / مؤتمر / يوم روحي, each with its icon and colour.
class _KindPicker extends StatelessWidget {
  const _KindPicker({required this.value, required this.onChanged});

  final EventKind value;
  final ValueChanged<EventKind> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final k in EventKind.values) ...[
            if (k != EventKind.values.first) const SizedBox(width: 8),
            Expanded(
              child: Bounce(
                onTap: () => onChanged(k),
                child: AnimatedContainer(
                  key: ValueKey('kind-${k.code}'),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  decoration: BoxDecoration(
                    color: k == value ? k.color : k.tint,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: k == value ? k.color : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Column(
                    children: [
                      AnimatedScale(
                        scale: k == value ? 1.15 : 1,
                        duration: const Duration(milliseconds: 220),
                        child: Icon(k.icon,
                            size: 28,
                            color: k == value
                                ? Colors.white
                                : AppColors.readable(k.color)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        k.label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: k == value
                              ? Colors.white
                              : AppColors.readable(k.color),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      );
}

/// A tappable day box; [onClear] adds a small ✕ when the day can be removed.
class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.icon,
    required this.text,
    required this.onPick,
    this.onClear,
    this.helper,
    this.muted = false,
  });

  final String label;
  final IconData icon;
  final String text;
  final VoidCallback onPick;
  final VoidCallback? onClear;
  final String? helper;
  final bool muted;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onPick,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            helperMaxLines: 2,
            prefixIcon: Icon(icon),
            suffixIcon: onClear == null
                ? null
                : IconButton(
                    tooltip: AppStrings.eventReturnDayClear,
                    icon: const Icon(Icons.close, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: onClear,
                  ),
            suffixIconConstraints:
                const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              text,
              maxLines: 1,
              style: TextStyle(
                  fontSize: 15, color: muted ? AppColors.muted : null),
            ),
          ),
        ),
      );
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    super.key,
    required this.label,
    required this.icon,
    required this.value,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final IconData icon;
  final String? value;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onPick,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
            suffixIcon: value == null
                ? null
                : IconButton(
                    tooltip: AppStrings.eventClearTime,
                    icon: const Icon(Icons.close, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: onClear,
                  ),
            suffixIconConstraints:
                const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value == null ? AppStrings.eventPickTime : formatTime(value),
              maxLines: 1,
              style: TextStyle(
                  fontSize: 15, color: value == null ? AppColors.muted : null),
            ),
          ),
        ),
      );
}
