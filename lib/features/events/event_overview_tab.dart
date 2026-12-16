import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/celebration.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../state/session_controller.dart';
import 'event_leader_sheet.dart';
import 'buses_screen.dart';
import 'event_look.dart';
import 'event_payments_view.dart' show EventFilter, owingFilter;
import 'event_rsvp_card.dart';

/// Where one item of getting an activity ready stands. The items are a
/// checklist worked on side by side, not one after another.
enum PrepStepState { done, started, todo, skipped }

/// Which item a step is; a tap goes by this, never by the label.
enum PrepStepKind { leader, jobs, preps, money, buses }

/// One step of «خطوات التجهيز».
typedef PrepStep = ({
  PrepStepKind kind,
  String label,
  PrepStepState state,
  String? note,
  EventHubTab? tab,

  /// How far along, 0..1; null for a step with nothing to count.
  double? progress,

  /// A lighter stretch after [progress]: started, not finished.
  double partial,

  /// What is left, in words; shown while the item is not done.
  String? hint,
});

/// The five items, worked out from the numbers we already have. Each stands
/// on its own: done, started (some of it done) or not started yet.
List<PrepStep> prepSteps(
  Event event,
  EventHubSummary? s,
  EventPaymentSummary? p, {
  DateTime? today,
}) {
  final days = daysUntil(event.endDate, today: today);
  final hub = s ?? const EventHubSummary();
  final money = p ?? const EventPaymentSummary(booked: 0, unpaid: 0);
  final hasJobs = hub.jobsTotal > 0;
  final hasPreps = hub.prepsTotal > 0;
  final hasMoney = money.booked > 0;
  final free = event.cost <= 0;
  final onTheDay = event.needsBuses &&
      isTripDayWindow(event.eventDate, until: event.endDate, today: today);
  // done: null when the item is not needed.
  PrepStep step(
    PrepStepKind kind,
    String label, {
    required bool? done,
    String? note,
    EventHubTab? tab,
    double? progress,
    double partial = 0,
    String? hint,
  }) =>
      (
        kind: kind,
        label: label,
        state: done == null
            ? PrepStepState.skipped
            : done
                ? PrepStepState.done
                : (progress ?? 0) > 0 || partial > 0
                    ? PrepStepState.started
                    : PrepStepState.todo,
        note: note,
        tab: tab,
        progress: progress,
        partial: partial,
        hint: hint,
      );
  return [
    step(
      PrepStepKind.leader,
      AppStrings.eventStepLeader,
      done: s?.leaderId != null,
      note: s?.leaderName,
      tab: EventHubTab.overview,
      hint: AppStrings.eventNoLeader,
    ),
    step(
      PrepStepKind.jobs,
      AppStrings.eventStepJobs,
      // No jobs is «مش مطلوب», as preps: readiness can still reach 100%.
      done: !hasJobs
          ? null
          : hub.jobsUnassigned == 0 && hub.jobsDone == hub.jobsTotal,
      note: !hasJobs
          ? AppStrings.eventStepNotNeeded
          : AppStrings.eventStepCount(hub.jobsDone, hub.jobsTotal),
      tab: EventHubTab.responsibilities,
      progress: !hasJobs ? null : hub.jobsDone / hub.jobsTotal,
      hint: !hasJobs
          ? null
          : hub.jobsUnassigned > 0
              ? AppStrings.jobsUnassigned(hub.jobsUnassigned)
              : AppStrings.eventHintJobsLeft(hub.jobsTotal - hub.jobsDone),
    ),
    step(
      PrepStepKind.preps,
      AppStrings.eventStepPreps,
      done: !hasPreps ? null : hub.prepsAccepted == hub.prepsTotal,
      note: !hasPreps
          ? AppStrings.eventStepNotNeeded
          : AppStrings.eventStepCount(hub.prepsAccepted, hub.prepsTotal),
      tab: EventHubTab.preps,
      progress: !hasPreps ? null : hub.prepsAccepted / hub.prepsTotal,
      hint: !hasPreps
          ? null
          : AppStrings.eventHintPrepsLeft(hub.prepsTotal - hub.prepsAccepted),
    ),
    step(
      PrepStepKind.money,
      AppStrings.eventStepMoney,
      // A free activity has nothing to collect: «مش مطلوب».
      done: free ? null : (!hasMoney ? false : money.allPaid),
      note: free
          ? AppStrings.eventStepNotNeeded
          : !hasMoney
              ? null
              // As the money ring: paid in full or started.
              : AppStrings.eventStepCount(money.paidSomething, money.booked),
      tab: EventHubTab.payments,
      progress: free || !hasMoney ? null : money.paidInFull / money.booked,
      partial: free || !hasMoney ? 0 : money.started / money.booked,
      hint: free
          ? null
          : !hasMoney
              ? AppStrings.eventHintNoBookings
              // As the payments tab: who paid nothing, who paid part.
              : money.notPaid == 0
                  ? AppStrings.stillOweCount(money.unpaid)
                  : money.started == 0
                      ? AppStrings.unpaidCount(money.notPaid)
                      : '${AppStrings.unpaidCount(money.notPaid)} • '
                          '${AppStrings.startedCount(money.started)}',
    ),
    // Only when the activity needs buses («هيحتاج أتوبيسات»).
    if (event.needsBuses)
      step(
        PrepStepKind.buses,
        AppStrings.eventStepDay,
        done: hub.busesReady || days < 0,
        // On the day itself: who is on; before it, the buses and the day.
        note: onTheDay
            ? AppStrings.tripDayCount(hub.checkedIn, hub.booked ?? money.booked)
            : hub.busesTotal == 0
                // The countdown is in the readiness header; here, the day.
                ? eventDateText(event)
                : '${AppStrings.busesSummary(hub.busesTotal)} • ${eventDateText(event)}',
        partial: hub.busesTotal > 0 ? 1 : 0,
        hint: hub.busesTotal == 0
            ? AppStrings.busesNone
            : hub.classesNoBus > 0
                ? AppStrings.busesClassesLeft(hub.classesNoBus)
                : hub.busesNoLeader > 0
                    ? AppStrings.busesLeadersLeft(hub.busesNoLeader)
                    : null,
      ),
  ];
}

/// The first tab: what waits for me, the trip facts, how ready it is, and
/// who is coming. Every card opens the tab it is about.
class EventOverviewTab extends StatelessWidget {
  const EventOverviewTab({
    super.key,
    required this.event,
    required this.summary,
    required this.payment,
    required this.onOpen,
    this.onOpenPayments,
    this.rsvp,
    this.isAdmin = false,
    this.onPickLeader,
    this.onTripDay,
    this.onBuses,
    this.today,
  });

  final Event event;

  /// Null until jobs and preps are read: the steps then wait.
  final EventHubSummary? summary;

  /// Null when the money could not be read.
  final EventPaymentSummary? payment;
  final void Function(EventHubTab tab) onOpen;

  /// Opens the payments tab on a filter (who still owes); without it the
  /// money step and the deadline open the tab as it is.
  final void Function(EventFilter filter)? onOpenPayments;

  void _openOwing() {
    final open = onOpenPayments;
    if (open == null) return onOpen(EventHubTab.payments);
    open(owingFilter(
        payment ?? const EventPaymentSummary(booked: 0, unpaid: 0)));
  }

  /// «جاي معانا؟».
  final Widget? rsvp;
  final bool isAdmin;

  /// Admin: opens the leader picker.
  final VoidCallback? onPickLeader;

  /// Opens the bus list; shown around the day for those who may tick it.
  final VoidCallback? onTripDay;

  /// «الأتوبيسات»: opens the bus screen; null leaves the step untappable and
  /// a servant without the row.
  final VoidCallback? onBuses;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final p = payment;
    final waiting = _waitingLines(s, p);
    // The admin and the leader run it: how ready it is comes right after
    // what waits on them. Everyone else: am I coming, then where and when.
    final runs = isAdmin || (s?.iLead ?? false);
    final rsvpCard =
        rsvp == null ? const <Widget>[] : [rsvp!, const SizedBox(height: 12)];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        if (onTripDay != null) _tripDayButton(),
        if (waiting.isNotEmpty) _waitingBanner(waiting),
        if (runs) _steps(context, s, p) else ...rsvpCard,
        // Without the steps card, the buses get a row of their own.
        if (!runs && event.needsBuses && onBuses != null && s != null)
          _busesRow(s),
        _headCard(s),
        if (runs) ...rsvpCard,
        if ((event.description ?? '').trim().isNotEmpty) _about(),
      ],
    );
  }

  /// The leader row shows once it is set, or to the admin who sets it.
  bool _showLeader(EventHubSummary? s) =>
      s != null && (isAdmin || s.leaderName != null);

  bool get _hasFacts =>
      (event.place ?? '').isNotEmpty ||
      event.meetTime != null ||
      event.returnTime != null ||
      event.isMultiDay ||
      event.capacity != null ||
      event.paymentDeadline != null;

  /// Everything waiting on the viewer, each with the tab it opens.
  List<(String, EventHubTab)> _waitingLines(
      EventHubSummary? s, EventPaymentSummary? p) {
    final lines = <(String, EventHubTab)>[];
    if (s != null) {
      if (s.myOpenJobs > 0) {
        lines.add((
          AppStrings.myOpenJobs(s.myOpenJobs),
          EventHubTab.responsibilities
        ));
      }
      if (s.myPrepsTodo > 0) {
        lines.add((AppStrings.myPrepsTodo(s.myPrepsTodo), EventHubTab.preps));
      }
      if (s.myPrepsReturned > 0) {
        lines.add(
            (AppStrings.myPrepsReturned(s.myPrepsReturned), EventHubTab.preps));
      }
      if ((isAdmin || s.iLead) && s.prepsPending > 0) {
        lines
            .add((AppStrings.prepsToReview(s.prepsPending), EventHubTab.preps));
      }
      if ((isAdmin || s.iLead) && s.jobsUnassigned > 0) {
        lines.add((
          AppStrings.jobsUnassigned(s.jobsUnassigned),
          EventHubTab.responsibilities
        ));
      }
    }
    final deadline = event.paymentDeadline;
    if ((isAdmin || (s?.iLead ?? false)) &&
        deadline != null &&
        p != null &&
        p.unpaid > 0 &&
        daysUntil(deadline, today: today) < 0) {
      lines.add((
        '${AppStrings.paymentOverdue}: ${AppStrings.stillOweCount(p.unpaid)}',
        EventHubTab.payments,
      ));
    }
    return lines;
  }

  Widget _tripDayButton() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FilledButton.icon(
          key: const ValueKey('trip-day'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.gold,
            foregroundColor: AppColors.goldText,
            minimumSize: const Size.fromHeight(56),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            textStyle: const TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontSize: 16,
                fontWeight: FontWeight.w800),
          ),
          onPressed: onTripDay,
          icon: const Icon(Icons.directions_bus_rounded),
          label: Text(
            summary == null || summary!.checkedIn == 0
                ? AppStrings.tripDayOpen
                : '${AppStrings.tripDayOpen} • '
                    '${AppStrings.tripDayCount(summary!.checkedIn, summary!.booked ?? payment?.booked ?? 0)}',
          ),
        ),
      );

  Widget _waitingBanner(List<(String, EventHubTab)> lines) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppColors.goldTint,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 4),
              child: Row(
                children: [
                  const _RingingIcon(
                      icon: Icons.notifications_active_rounded,
                      color: AppColors.goldText),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      AppStrings.waitingOnYou,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldText),
                    ),
                  ),
                  PopOnIncrease(
                    value: lines.length,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 24, minHeight: 24),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppColors.gold,
                        shape: BoxShape.circle,
                      ),
                      child: AnimatedCount(
                        value: lines.length,
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.goldText),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final (text, tab) in lines)
              InkWell(
                onTap: () => onOpen(tab),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 10, 6),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(_tabIcon(tab),
                            size: 17, color: AppColors.goldText),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(text,
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ),
                      const Icon(Icons.chevron_left_rounded,
                          color: AppColors.goldText),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 6),
          ],
        ),
      );

  /// «الأتوبيسات» for a servant: what is left to set up for a helper, their
  /// bus for a bus leader, the bus of their class for anyone else.
  Widget _busesRow(EventHubSummary s) {
    final mine = s.myBus;
    final text = s.canEditBuses
        ? s.busesTotal == 0
            ? AppStrings.busesNone
            : s.classesNoBus > 0
                ? AppStrings.busesClassesLeft(s.classesNoBus)
                : s.busesNoLeader > 0
                    ? AppStrings.busesLeadersLeft(s.busesNoLeader)
                    : AppStrings.busesSummary(s.busesTotal)
        : mine != null
            ? AppStrings.busesMine(mine)
            : AppStrings.busesOfMyClass;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: const ValueKey('servant-buses'),
        onTap: onBuses,
        leading:
            const Icon(Icons.directions_bus_rounded, color: AppColors.navy),
        title: const Text(AppStrings.busesScreenTitle,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        subtitle: Text(text,
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
        trailing:
            const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
      ),
    );
  }

  static IconData _tabIcon(EventHubTab tab) => switch (tab) {
        EventHubTab.overview => Icons.dashboard_rounded,
        EventHubTab.responsibilities => Icons.checklist_rounded,
        EventHubTab.preps => Icons.menu_book_rounded,
        EventHubTab.payments => Icons.payments_rounded,
      };

  /// The leader, then the trip facts; nothing when there is neither.
  Widget _headCard(EventHubSummary? s) {
    final facts = _hasFacts ? _factRows(s) : const <Widget>[];
    final leader = _showLeader(s);
    if (!leader && facts.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (leader)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _LeaderStrip(
                  name: s!.leaderName,
                  canPick: isAdmin,
                  onTap: isAdmin ? onPickLeader : null,
                ),
              ),
            ...facts,
          ],
        ),
      ),
    );
  }

  List<Widget> _factRows(EventHubSummary? s) {
    final booked = s?.booked ?? payment?.booked ?? 0;
    final deadline = event.paymentDeadline;
    final overdue = deadline != null &&
        daysUntil(deadline, today: today) < 0 &&
        (payment?.unpaid ?? 0) > 0;
    Widget row(IconData icon, String label, String value,
            {VoidCallback? onTap, Color? color, Widget? trailing}) =>
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: (color ?? event.kind.color).withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon,
                      size: 19,
                      color: AppColors.readable(color ?? event.kind.color)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.muted)),
                      Text(value,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
        );

    // The day only when there is more than one to tell apart.
    String when(DateTime day, String? time) => [
          if (event.isMultiDay) AppDateUtils.formatWeekdayMonth(day),
          if (time != null) formatTime(time),
        ].join('، ');

    final map = event.mapUrl;
    return [
      if ((event.place ?? '').isNotEmpty)
        row(
          Icons.place_rounded,
          AppStrings.eventPlace,
          event.place!,
          onTap: map == null
              ? null
              : () => launchUrl(Uri.parse(map),
                  mode: LaunchMode.externalApplication),
          trailing: map == null
              ? null
              : const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(AppStrings.eventOpenMap,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy)),
                    Icon(Icons.map_rounded, size: 18, color: AppColors.navy),
                  ],
                ),
        ),
      if (event.meetTime != null)
        row(Icons.groups_rounded, AppStrings.eventMeet,
            when(event.eventDate, event.meetTime)),
      if (event.isMultiDay || event.returnTime != null)
        row(
          Icons.home_rounded,
          AppStrings.eventReturn,
          when(event.endDate, event.returnTime),
          trailing: event.isMultiDay
              ? EventChip(
                  label: AppStrings.eventDaysCount(
                      event.endDate.difference(event.eventDate).inDays + 1),
                  color: AppColors.readable(event.kind.color),
                )
              : null,
        ),
      if (event.capacity != null)
        row(
          Icons.event_seat_rounded,
          AppStrings.eventSeats,
          AppStrings.eventSeatsOf(booked, event.capacity!),
          trailing: EventChip(
            label: AppStrings.eventSeatsLeft(
                (event.capacity! - booked).clamp(0, 9999)),
            color: AppColors.readable(
                booked >= event.capacity! ? AppColors.coral : AppColors.olive),
          ),
        ),
      if (deadline != null)
        row(
          Icons.event_busy_rounded,
          AppStrings.paymentDeadline,
          AppDateUtils.formatDate(deadline),
          color: overdue ? AppColors.danger : AppColors.gold,
          onTap: _openOwing,
          trailing: overdue
              ? const EventChip(
                  label: AppStrings.paymentOverdue, color: AppColors.danger)
              : null,
        ),
    ];
  }

  Widget _steps(
      BuildContext context, EventHubSummary? s, EventPaymentSummary? p) {
    final steps = prepSteps(event, s, p, today: today);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StepsTitle(steps: steps, value: readiness(s, p)),
                const SizedBox(height: 8),
                for (var i = 0; i < steps.length; i++)
                  _StepRow(
                    index: i,
                    step: steps[i],
                    last: i == steps.length - 1,
                    onTap: switch (steps[i].kind) {
                      PrepStepKind.leader => isAdmin ? onPickLeader : null,
                      PrepStepKind.buses => onBuses,
                      PrepStepKind.money => _openOwing,
                      _ => steps[i].tab == null
                          ? null
                          : () => onOpen(steps[i].tab!),
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _about() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                AppStrings.eventAbout,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy),
              ),
              const SizedBox(height: 6),
              Text(event.description!.trim(),
                  style: const TextStyle(fontSize: 13, height: 1.6)),
            ],
          ),
        ),
      );
}

/// Formerly grew in with a bounce; now shows still.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.child, this.index = 0});

  final Widget child;
  final int index;

  // Kept as a name for where it sits; it no longer moves.
  @override
  Widget build(BuildContext context) => child;
}

/// The banner's bell (it used to swing; now still).
class _RingingIcon extends StatelessWidget {
  const _RingingIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Icon(icon, size: 20, color: color);
}

/// A thin bar that fills to [progress], with a lighter [partial] after it.
class _StepBar extends StatelessWidget {
  const _StepBar({
    required this.progress,
    required this.partial,
    required this.color,
    required this.index,
  });

  final double progress;
  final double partial;
  final Color color;
  final int index;

  @override
  Widget build(BuildContext context) => Builder(
        builder: (_) {
          Widget fill(double f, Color c) => Positioned.fill(
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: f.clamp(0.0, 1.0),
                  child: ColoredBox(color: c),
                ),
              );
          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 5,
              child: Stack(
                children: [
                  const Positioned.fill(
                      child: ColoredBox(color: Color(0xFFEDEFF3))),
                  if (partial > 0)
                    fill(progress + partial, color.withValues(alpha: 0.35)),
                  fill(progress, color),
                ],
              ),
            ),
          );
        },
      );
}

/// The top of the steps card: how ready it is and the next step, with a
/// strip of the five steps. The countdown is in the page header already.
/// «خطوات التجهيز» with how ready it is beside it: the one progress
/// display of the activity.
class _StepsTitle extends StatelessWidget {
  const _StepsTitle({required this.steps, required this.value});

  final List<PrepStep> steps;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final counted =
        steps.where((s) => s.state != PrepStepState.skipped).toList();
    final done = counted.where((s) => s.state == PrepStepState.done).length;
    final ready = value ?? (counted.isEmpty ? 0.0 : done / counted.length);
    final pct = (ready * 100).round();
    final left = steps
        .where((s) =>
            s.state == PrepStepState.started || s.state == PrepStepState.todo)
        .length;
    final color = ready >= 1
        ? AppColors.success
        : ready >= 0.5
            ? AppColors.goldText
            : AppColors.coralText;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(AppStrings.eventStepsTitle,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy)),
              Text(
                left == 0
                    ? AppStrings.eventAllReady
                    : AppStrings.eventItemsLeft(left),
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: left == 0 ? AppColors.success : AppColors.goldText),
              ),
            ],
          ),
        ),
        Container(
          key: const ValueKey('readiness'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('$pct%',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: color)),
        ),
      ],
    );
  }
}

/// The leader in the head card: the initial in a slowly turning gold ring
/// with a star that pops in, or an empty seat the admin taps to choose one.
class _LeaderStrip extends StatelessWidget {
  const _LeaderStrip({required this.name, required this.canPick, this.onTap});

  final String? name;
  final bool canPick;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final n = name;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: n == null
                    ? const Color(0xFFD5D8E0)
                    : AppColors.gold.withValues(alpha: 0.45)),
            gradient: n == null
                ? null
                : LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    colors: [
                      AppColors.goldTint,
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
          ),
          child: Row(
            children: [
              n == null ? const _EmptySeat() : _LeaderAvatar(name: n),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Flexible(
                          child: Text(AppStrings.eventLeader,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted)),
                        ),
                        if (n != null) ...[
                          const SizedBox(width: 4),
                          const _PopIn(
                            index: 5,
                            child: Icon(Icons.star_rounded,
                                size: 14, color: AppColors.gold),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      n ?? AppStrings.eventNoLeader,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: n == null ? AppColors.muted : AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              if (canPick && n == null)
                const EventChip(
                  label: AppStrings.eventPickLeaderShort,
                  icon: Icons.person_add_rounded,
                  color: AppColors.navy,
                )
              else if (canPick)
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                      color: AppColors.navyTint, shape: BoxShape.circle),
                  child: const Icon(Icons.edit_rounded,
                      size: 16, color: AppColors.navy),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The leader's initial inside a gold ring.
class _LeaderAvatar extends StatelessWidget {
  const _LeaderAvatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 48,
        child: Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [
              AppColors.gold,
              Color(0x26E8A93B),
              Color(0xB3EF7D00),
              AppColors.gold,
            ]),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: InitialAvatar(name: name, size: 38, color: AppColors.gold),
          ),
        ),
      );
}

/// An empty chair: no leader yet.
class _EmptySeat extends StatelessWidget {
  const _EmptySeat();

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFF0F1F5),
          border: Border.all(color: const Color(0xFFD5D8E0), width: 1.5),
        ),
        child: const Icon(Icons.person_add_alt_1_rounded,
            size: 22, color: AppColors.muted),
      );
}

/// One checklist item: a box that is ticked, part-filled or empty, the
/// label with its count, a bar while it is under way and what is left.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.step,
    required this.last,
    this.onTap,
  });

  final int index;
  final PrepStep step;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final state = step.state;
    final done = state == PrepStepState.done;
    final started = state == PrepStepState.started;
    final skipped = state == PrepStepState.skipped;
    final progress = step.progress;
    final Widget box = switch (state) {
      PrepStepState.done => _PopIn(
          index: index,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: AppColors.success,
              borderRadius: BorderRadius.circular(8),
            ),
            child:
                const Icon(Icons.check_rounded, size: 18, color: Colors.white),
          ),
        ),
      // Under way: a ring that fills to how far along it is.
      PrepStepState.started => SizedBox.square(
          dimension: 26,
          child: CircularProgressIndicator(
            value: ((progress ?? 0) + step.partial).clamp(0.08, 1.0),
            strokeWidth: 3.5,
            strokeCap: StrokeCap.round,
            backgroundColor: AppColors.gold.withValues(alpha: 0.2),
            color: AppColors.gold,
          ),
        ),
      PrepStepState.todo => Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFC9CDD6), width: 2),
          ),
        ),
      PrepStepState.skipped => Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: const Color(0xFFF0F1F5),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.remove_rounded,
              size: 16, color: AppColors.muted),
        ),
    };
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                box,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 300),
                              style: TextStyle(
                                fontFamily: AppTheme.fontFamily,
                                fontSize: 14.5,
                                fontWeight:
                                    started ? FontWeight.w800 : FontWeight.w600,
                                color: done || skipped
                                    ? AppColors.muted
                                    : const Color(0xFF1F2430),
                                decoration: done
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationColor: AppColors.muted,
                              ),
                              child: Text(step.label),
                            ),
                          ),
                          // Wraps rather than pushing past a small phone's
                          // edge («أتوبيسين • السبت 18 ديسمبر»).
                          if (step.note != null)
                            Flexible(
                              child: Text(step.note!,
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: started
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: started
                                          ? AppColors.goldText
                                          : AppColors.muted)),
                            ),
                          if (onTap != null)
                            const Icon(Icons.chevron_left_rounded,
                                size: 18, color: AppColors.muted),
                        ],
                      ),
                      if (progress != null && !done) ...[
                        const SizedBox(height: 6),
                        _StepBar(
                          progress: progress,
                          partial: step.partial,
                          index: index,
                          color: started
                              ? AppColors.gold
                              : AppColors.navyLight.withValues(alpha: 0.5),
                        ),
                      ],
                      if (!done && !skipped && step.hint != null) ...[
                        const SizedBox(height: 4),
                        Text(step.hint!,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: started
                                    ? AppColors.goldText
                                    : AppColors.muted)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!last)
          const Divider(
              height: 1, thickness: 1, indent: 38, color: Color(0xFFEEF0F4)),
      ],
    );
  }
}

/// The overview with the page's numbers: «جاي معانا؟», the leader picker, the
/// bus list and a cheer once everyone has paid or every prep is accepted.
class LiveEventOverview extends StatefulWidget {
  const LiveEventOverview({
    super.key,
    required this.event,
    required this.onOpen,
    required this.summary,
    required this.payment,
    this.onOpenPayments,
    this.onChanged,
    this.today,
  });

  final Event event;
  final EventHubSummary? summary;
  final EventPaymentSummary? payment;
  final void Function(EventHubTab tab) onOpen;

  /// Opens the payments tab on a filter.
  final void Function(EventFilter filter)? onOpenPayments;

  /// The leader or the bus list changed: the page reads its numbers again.
  final VoidCallback? onChanged;
  final DateTime? today;

  @override
  State<LiveEventOverview> createState() => _LiveEventOverviewState();
}

class _LiveEventOverviewState extends State<LiveEventOverview> {
  /// Cheered once per activity per app run.
  static final _cheered = <String>{};

  @override
  void didUpdateWidget(LiveEventOverview old) {
    super.didUpdateWidget(old);
    _maybeCheer();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeCheer());
  }

  void _maybeCheer() {
    final id = widget.event.id;
    final p = widget.payment;
    final s = widget.summary;
    final paid = p != null && p.allPaid;
    final preps =
        s != null && s.prepsTotal > 0 && s.prepsAccepted == s.prepsTotal;
    if (!paid && !preps) return;
    if (!_cheered.add(id)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Celebration.show(context);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(paid
            ? AppStrings.eventAllPaidCheer
            : AppStrings.eventAllPrepsCheer),
      ));
    });
  }

  Future<void> _pickLeader() async {
    final changed = await showLeaderPicker(
      context,
      eventId: widget.event.id,
      currentId: widget.summary?.leaderId,
      repo: const EventHubRepository(),
    );
    if (changed) widget.onChanged?.call();
  }

  /// The one bus screen; [tab] picks the tab it opens on.
  Future<void> _openBuses({BusTab? tab}) async {
    final session = context.read<SessionController>();
    final s = widget.summary;
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => BusesScreen(
        event: widget.event,
        canEdit: (s?.canEditBuses ?? false) || session.isAdmin,
        canTick: (s?.canCheckIn ?? false) || session.isAdmin,
        canPickHelpers: session.isAdmin || (s?.iLead ?? false),
        initialTab: tab,
        myBus: s?.myBus,
      ),
    ));
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionController>();
    final s = widget.summary;
    final canTick = (s?.canCheckIn ?? false) || session.isAdmin;
    final showTripDay = canTick &&
        widget.event.needsBuses &&
        isTripDayWindow(widget.event.eventDate,
            until: widget.event.endDate, today: widget.today);
    return EventOverviewTab(
      event: widget.event,
      summary: s,
      payment: widget.payment,
      onOpen: widget.onOpen,
      onOpenPayments: widget.onOpenPayments,
      isAdmin: session.isAdmin,
      onPickLeader: _pickLeader,
      onTripDay: showTripDay ? () => _openBuses(tab: BusTab.boarding) : null,
      // sees_buses already covers editing and leading a bus.
      onBuses: (s?.seesBuses ?? false) || session.isAdmin ? _openBuses : null,
      today: widget.today,
      rsvp: EventRsvpCard.of(
        widget.event.id,
        // The leader sees and asks every servant, like the admin.
        seesEveryone: session.canAskEvents || (s?.iLead ?? false),
        asksClass: !session.asksAllServants && !(s?.iLead ?? false),
      ),
    );
  }
}
