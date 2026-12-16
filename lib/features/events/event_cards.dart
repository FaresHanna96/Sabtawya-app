import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/date_cube.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import 'event_look.dart';

/// The nearest coming activity, big and navy at the top of the list: what and
/// where, what it costs, a countdown, how ready it is and how the bookings stand.
class EventHeroCard extends StatelessWidget {
  const EventHeroCard({
    super.key,
    required this.event,
    required this.onTap,
    this.summary,
    this.hub,
    this.today,
    this.trailing,
  });

  final Event event;
  final EventPaymentSummary? summary;
  final EventHubSummary? hub;
  final VoidCallback onTap;

  /// The edit menu, for the admin and the leader.
  final Widget? trailing;

  /// Tests pin the day.
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final days = daysUntil(event.eventDate, today: today);
    final ready = readiness(hub, summary);
    final booked = hub?.booked ?? summary?.booked;
    final seatsLeft = event.capacity == null
        ? null
        : (event.capacity! - (booked ?? 0)).clamp(0, 9999);
    final line = [
      if (ready != null) AppStrings.eventReadiness((ready * 100).round()),
      if (booked != null && booked > 0) AppStrings.eventBookedChip(booked),
      if (event.cost > 0 && (summary?.notPaid ?? 0) > 0)
        AppStrings.unpaidCount(summary!.notPaid),
      // Seats only when they are running out.
      if (seatsLeft != null && seatsLeft <= 5)
        AppStrings.eventSeatsLeft(seatsLeft),
    ].join('  •  ');
    final where = [
      if ((event.place ?? '').isNotEmpty) event.place!,
      if (event.meetTime != null) formatTime(event.meetTime),
    ].join(' • ');

    return Bounce(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          gradient: AppGradients.navyHeader,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.25),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(event.kind.icon,
                              size: 15, color: Colors.white70),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              AppStrings.eventNext(event.kind.label),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.white70),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Hero(
                        tag: 'event-title-${event.id}',
                        child: Material(
                          type: MaterialType.transparency,
                          child: Text(
                            event.title,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        eventDateText(event),
                        style: const TextStyle(
                            fontSize: 12.5, color: Colors.white70),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.payments_rounded,
                              size: 14, color: AppColors.gold),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              event.cost <= 0
                                  ? AppStrings.eventFree
                                  : AppStrings.costEach(
                                      EventMoneyBadge._money(event.cost)),
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                      if (where.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.place_rounded,
                                size: 14, color: AppColors.gold),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                where,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12.5, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _Countdown(
                    days: days < 0 ? 0 : days,
                    ongoing: isOngoing(event, today: today)),
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 2),
                    child: SizedBox(width: 32, child: trailing),
                  ),
              ],
            ),
            if (line.isNotEmpty) ...[
              const SizedBox(height: 12),
              // One line, not a bar and four chips: the numbers live in
              // the trip.
              Text(
                line,
                key: const ValueKey('hero-summary'),
                style: const TextStyle(
                    fontSize: 12.5,
                    color: Colors.white,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.days, this.ongoing = false});

  final int days;

  /// A stay-over on its second day or later.
  final bool ongoing;

  @override
  Widget build(BuildContext context) {
    final soon = days <= 1;
    final box = Container(
      constraints: const BoxConstraints(minWidth: 64),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.gold,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            soon
                ? (ongoing
                    ? AppStrings.eventOngoing
                    : days == 0
                        ? AppStrings.eventToday
                        : AppStrings.eventTomorrow)
                : '$days',
            style: TextStyle(
              fontSize: soon ? 15 : 24,
              height: 1.1,
              fontWeight: FontWeight.w900,
              color: AppColors.goldText,
            ),
          ),
          if (!soon)
            Text(
              days <= 10 ? AppStrings.daysUnit : AppStrings.dayUnit,
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.goldText),
            ),
        ],
      ),
    );
    return box;
  }
}

/// One activity in the list: its date coloured by kind, the kind and place,
/// how jobs and preps stand, and its money badge.
class EventRow extends StatelessWidget {
  const EventRow({
    super.key,
    required this.event,
    required this.onTap,
    this.summary,
    this.hub,
    this.past = false,
    this.trailing,
    this.today,
  });

  final Event event;
  final EventPaymentSummary? summary;
  final EventHubSummary? hub;
  final VoidCallback onTap;

  /// Over: shown softer.
  final bool past;

  /// The admin's edit / delete menu.
  final Widget? trailing;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final kind = event.kind;
    final sub = [
      kind.label,
      if ((event.place ?? '').isNotEmpty) event.place!,
    ].join(' • ');
    return Opacity(
      opacity: past ? 0.62 : 1,
      child: Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
            child: Row(
              children: [
                DateCube(date: event.eventDate, color: kind.color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Hero(
                        tag: 'event-title-${event.id}',
                        child: Material(
                          type: MaterialType.transparency,
                          child: Text(
                            event.title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      // The countdown first, so a long place is what gets
                      // cut, never «باقي 5 أيام».
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: eventCountdown(event, today: today),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: past
                                  ? AppColors.muted
                                  : AppColors.readable(kind.color),
                            ),
                          ),
                          TextSpan(text: ' • $sub'),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                EventMoneyBadge(event: event, summary: summary),
                if (trailing != null) trailing! else const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The money on an activity's row: «3 لسه ما دفعوش» (or «كله دفع ✓») over the
/// price; the price alone while nobody has booked.
class EventMoneyBadge extends StatelessWidget {
  const EventMoneyBadge({super.key, required this.event, this.summary});

  final Event event;
  final EventPaymentSummary? summary;

  static String _money(double v) => v.toStringAsFixed(0);

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final price = '${_money(event.cost)} ج.م';
    // One marker: what needs doing, else what it costs.
    final (String text, Color color) = event.cost <= 0
        ? (AppStrings.eventFree, AppColors.olive)
        : s == null || s.booked == 0
            ? (price, AppColors.olive)
            : s.allPaid
                ? (AppStrings.everyonePaid, AppColors.success)
                : s.notPaid > 0
                    ? (AppStrings.unpaidCount(s.notPaid), AppColors.coral)
                    : (AppStrings.startedCount(s.started), AppColors.gold);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.readable(color),
        ),
      ),
    );
    if (event.cost <= 0 || text == price) return badge;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(height: 4),
        Text(
          price,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }
}
