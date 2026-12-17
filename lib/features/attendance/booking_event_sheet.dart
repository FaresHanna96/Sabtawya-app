import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/event.dart';
import '../../data/repositories/event_repository.dart';
import '../events/event_look.dart';
import '../events/payment_status.dart';

/// The event picked for a child, and where the child stands in it.
typedef BookingChoice = ({Event event, ChildEventBalance line});

/// «يحجز في إيه؟»: several events are coming, so the servant says which one
/// this child is booking. Each shows where the child stands in it already.
Future<BookingChoice?> showBookingEventSheet(
  BuildContext context, {
  required String childId,
  required String childName,
  required List<Event> events,
}) =>
    showModalBottomSheet<BookingChoice>(
      context: context,
      isScrollControlled: true,
      // Over the bottom bar, like the payment window it leads to.
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _BookingEventSheet(
        childId: childId,
        childName: childName,
        events: events,
      ),
    );

class _BookingEventSheet extends StatefulWidget {
  const _BookingEventSheet({
    required this.childId,
    required this.childName,
    required this.events,
  });

  final String childId;
  final String childName;
  final List<Event> events;

  @override
  State<_BookingEventSheet> createState() => _BookingEventSheetState();
}

class _BookingEventSheetState extends State<_BookingEventSheet> {
  /// The child's line in each event (eventId -> line); null while reading.
  Map<String, ChildEventBalance>? _lines;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final lines = await const EventRepository().childBalances(widget.childId);
      if (!mounted) return;
      setState(() => _lines = {for (final l in lines) l.eventId: l});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              AppStrings.bookWhich,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            Text(
              widget.childName,
              style: const TextStyle(fontSize: 14, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            if (_failed) ...[
              const Text(
                AppStrings.bookWhichFailed,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text(AppStrings.retry),
              ),
            ] else
              for (final e in widget.events)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _EventRow(
                    event: e,
                    line: _lines?[e.id],
                    reading: _lines == null,
                    onTap: (line) =>
                        Navigator.pop(context, (event: e, line: line)),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.line,
    required this.reading,
    required this.onTap,
  });

  final Event event;

  /// Null while reading, or when this person cannot see it.
  final ChildEventBalance? line;
  final bool reading;
  final ValueChanged<ChildEventBalance> onTap;

  static String _money(double v) => v.toStringAsFixed(0);

  @override
  Widget build(BuildContext context) {
    final kind = event.kind;
    final line = this.line;
    final state = line == null ? null : PayState.of(line);
    final free = event.cost <= 0;
    final booked = state != null && state != PayState.notBooked;
    final price = free
        ? AppStrings.eventFree
        : state == PayState.partial
            ? AppStrings.leftOnThem(_money(line!.remaining))
            : AppStrings.costEach(_money(event.cost));
    return Material(
      color: booked ? state.tint.withValues(alpha: 0.45) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: booked
              ? state.color.withValues(alpha: 0.35)
              : AppColors.navy.withValues(alpha: 0.14),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('book-${event.id}'),
        onTap: line == null ? null : () => onTap(line),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: kind.tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(kind.icon, color: kind.color, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        height: 1.35,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${kind.label} • ${event.eventDate.day} '
                      '${AppDateUtils.monthName(event.eventDate.month)} • '
                      '${eventCountdown(event)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (state != null)
                          StatusPill(state: state, text: _status(state, free))
                        else if (reading)
                          const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        Text(
                          price,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Mirrored in this right-to-left app: it points left, onward.
              if (line != null)
                const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }

  /// The card's own words for where the child stands.
  static String _status(PayState state, bool free) => switch (state) {
        PayState.notBooked => AppStrings.tripNotBooked,
        PayState.booked => AppStrings.bookedNoPay,
        PayState.partial => AppStrings.bookedPartShort,
        PayState.paid =>
          free ? AppStrings.freeBookedPill : AppStrings.bookedPaidShort,
      };
}
