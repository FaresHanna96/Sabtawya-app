import 'dart:math' as math;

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
import 'event_buses_card.dart';
import 'event_look.dart';
import 'event_rsvp_card.dart';
import 'trip_day_screen.dart';

/// Where one item of getting an activity ready stands. The items are a
/// checklist worked on side by side, not one after another.
enum PrepStepState { done, started, todo, skipped }

/// One step of «خطوات التجهيز».
typedef PrepStep = ({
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
  final raw =
      <(String, bool?, String?, EventHubTab?, double?, double, String?)>[
    // (label, done? (null = not needed), note, tab, progress, partial, hint)
    (
      AppStrings.eventStepLeader,
      s?.leaderId != null,
      s?.leaderName,
      EventHubTab.overview,
      null,
      0,
      AppStrings.eventNoLeader,
    ),
    (
      AppStrings.eventStepJobs,
      !hasJobs
          ? false
          : hub.jobsUnassigned == 0 && hub.jobsDone == hub.jobsTotal,
      !hasJobs ? null : AppStrings.eventStepCount(hub.jobsDone, hub.jobsTotal),
      EventHubTab.responsibilities,
      !hasJobs ? null : hub.jobsDone / hub.jobsTotal,
      0,
      !hasJobs
          ? AppStrings.eventHintNoJobs
          : hub.jobsUnassigned > 0
              ? AppStrings.jobsUnassigned(hub.jobsUnassigned)
              : AppStrings.eventHintJobsLeft(hub.jobsTotal - hub.jobsDone),
    ),
    (
      AppStrings.eventStepPreps,
      !hasPreps ? null : hub.prepsAccepted == hub.prepsTotal,
      !hasPreps
          ? AppStrings.eventStepNotNeeded
          : AppStrings.eventStepCount(hub.prepsAccepted, hub.prepsTotal),
      EventHubTab.preps,
      !hasPreps ? null : hub.prepsAccepted / hub.prepsTotal,
      0,
      !hasPreps
          ? null
          : AppStrings.eventHintPrepsLeft(hub.prepsTotal - hub.prepsAccepted),
    ),
    (
      AppStrings.eventStepMoney,
      !hasMoney ? false : money.allPaid,
      !hasMoney
          ? null
          // As the money ring: paid in full or started.
          : AppStrings.eventStepCount(money.paidSomething, money.booked),
      EventHubTab.payments,
      !hasMoney ? null : money.paidInFull / money.booked,
      !hasMoney ? 0 : money.started / money.booked,
      !hasMoney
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
    (
      AppStrings.eventStepDay,
      hub.busesReady || days < 0,
      hub.busesTotal == 0
          // The countdown is in the readiness header; here, the day itself.
          ? eventDateText(event)
          : '${AppStrings.busesSummary(hub.busesTotal)} • ${eventDateText(event)}',
      EventHubTab.responsibilities,
      null,
      hub.busesTotal > 0 ? 1 : 0,
      hub.busesTotal == 0
          ? AppStrings.busesNone
          : hub.classesNoBus > 0
              ? AppStrings.busesClassesLeft(hub.classesNoBus)
              : hub.busesNoLeader > 0
                  ? AppStrings.busesLeadersLeft(hub.busesNoLeader)
                  : null,
    ),
  ];
  final steps = <PrepStep>[];
  for (final (label, done, note, tab, progress, partial, hint) in raw) {
    final PrepStepState state;
    if (done == null) {
      state = PrepStepState.skipped;
    } else if (done) {
      state = PrepStepState.done;
    } else if ((progress ?? 0) > 0 || partial > 0) {
      state = PrepStepState.started;
    } else {
      state = PrepStepState.todo;
    }
    steps.add((
      label: label,
      state: state,
      note: note,
      tab: tab,
      progress: progress,
      partial: partial,
      hint: hint,
    ));
  }
  return steps;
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

  /// «جاي معانا؟».
  final Widget? rsvp;
  final bool isAdmin;

  /// Admin: opens the leader picker.
  final VoidCallback? onPickLeader;

  /// Opens the bus list; shown around the day for those who may tick it.
  final VoidCallback? onTripDay;

  /// «توزيع الأتوبيسات»: opens the bus list; null opens the «المهام» tab.
  final VoidCallback? onBuses;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final p = payment;
    final waiting = _waitingLines(s, p);
    var i = 0;
    Widget item(Widget child) => FadeSlideIn(index: i++, child: child);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        if (onTripDay != null) item(_tripDayButton()),
        item(_headCard(s, p)),
        if (waiting.isNotEmpty) item(_waitingBanner(waiting)),
        item(_steps(context, s, p)),
        if (rsvp != null) ...[item(rsvp!), const SizedBox(height: 12)],
        if ((event.description ?? '').trim().isNotEmpty) item(_about()),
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
        child: Pulse(
          minScale: 0.98,
          maxScale: 1.02,
          child: FilledButton.icon(
            key: const ValueKey('trip-day'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.goldText,
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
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

  static IconData _tabIcon(EventHubTab tab) => switch (tab) {
        EventHubTab.overview => Icons.dashboard_rounded,
        EventHubTab.responsibilities => Icons.checklist_rounded,
        EventHubTab.preps => Icons.menu_book_rounded,
        EventHubTab.payments => Icons.payments_rounded,
      };

  /// The first card: how ready it is, the leader, then the trip facts.
  Widget _headCard(EventHubSummary? s, EventPaymentSummary? p) {
    final facts = _hasFacts ? _factRows(s) : const <Widget>[];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ReadinessHeader(
            steps: prepSteps(event, s, p, today: today),
            value: readiness(s, p),
            leader: !_showLeader(s)
                ? null
                : _LeaderStrip(
                    name: s!.leaderName,
                    canPick: isAdmin,
                    onTap: isAdmin ? onPickLeader : null,
                  ),
          ),
          if (facts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Column(
                children: [
                  // The facts drop in one after another under the header.
                  for (var k = 0; k < facts.length; k++)
                    FadeSlideIn(index: 4 + k, offset: 10, child: facts[k]),
                ],
              ),
            ),
        ],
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
                              fontSize: 11.5, color: AppColors.muted)),
                      Text(value,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
        );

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
      if (event.isMultiDay)
        row(
          Icons.date_range_rounded,
          AppStrings.eventReturnDayLabel,
          '${AppDateUtils.formatDayDate(event.endDate)}'
          ' • ${AppStrings.eventDaysCount(event.endDate.difference(event.eventDate).inDays + 1)}',
        ),
      if (event.meetTime != null || event.returnTime != null)
        row(
          Icons.schedule_rounded,
          [
            if (event.meetTime != null) AppStrings.eventMeet,
            if (event.returnTime != null) AppStrings.eventReturn,
          ].join(' / '),
          [
            if (event.meetTime != null) formatTime(event.meetTime),
            if (event.returnTime != null) formatTime(event.returnTime),
          ].join('  ←  '),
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
          onTap: () => onOpen(EventHubTab.payments),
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
                const Text(AppStrings.eventStepsTitle,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.muted)),
                const SizedBox(height: 8),
                for (var i = 0; i < steps.length; i++)
                  _StepRow(
                    index: i,
                    step: steps[i],
                    last: i == steps.length - 1,
                    onTap: steps[i].tab == null
                        ? null
                        : steps[i].label == AppStrings.eventStepDay
                            ? (onBuses ??
                                () => onOpen(EventHubTab.responsibilities))
                            : steps[i].tab == EventHubTab.overview
                            ? (isAdmin ? onPickLeader : null)
                            : () => onOpen(steps[i].tab!),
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

/// Runs [builder] from 0 to 1 once, after a delay set by [index], so rows
/// play one after another. "Reduce motion" shows the end at once.
class _Staged extends StatelessWidget {
  const _Staged({
    required this.index,
    required this.builder,
    this.child,
    this.duration = 520,
    this.curve = Curves.easeOutCubic,
  });

  final int index;
  final int duration;
  final Curve curve;
  final Widget Function(BuildContext, double, Widget?) builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return builder(context, 1, child);
    final delay = 120 + 110 * index.clamp(0, 8);
    final total = delay + duration;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: curve),
      builder: builder,
      child: child,
    );
  }
}

/// Grows its child from nothing with a little bounce.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) => _Staged(
        index: index,
        duration: 700,
        curve: Curves.elasticOut,
        child: child,
        builder: (_, t, c) => Transform.scale(scale: t, child: c),
      );
}

/// An icon that swings like a bell once when it shows.
class _RingingIcon extends StatelessWidget {
  const _RingingIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => _Staged(
        index: 0,
        duration: 1100,
        curve: Curves.linear,
        child: Icon(icon, size: 20, color: color),
        builder: (_, v, c) => Transform.rotate(
          angle: math.sin(v * math.pi * 6) * 0.35 * (1 - v),
          alignment: Alignment.topCenter,
          child: c,
        ),
      );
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
  Widget build(BuildContext context) => _Staged(
        index: index,
        duration: 900,
        builder: (_, t, __) {
          Widget fill(double f, Color c) => Positioned.fill(
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: (f * t).clamp(0.0, 1.0),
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
class _ReadinessHeader extends StatelessWidget {
  const _ReadinessHeader({
    required this.steps,
    required this.value,
    this.leader,
  });

  final List<PrepStep> steps;
  final double? value;

  /// The leader, under the strip; null when there is none to show.
  final Widget? leader;

  @override
  Widget build(BuildContext context) {
    final counted =
        steps.where((s) => s.state != PrepStepState.skipped).toList();
    final done = counted.where((s) => s.state == PrepStepState.done).length;
    final ready = value ?? (counted.isEmpty ? 0.0 : done / counted.length);
    final pct = (ready * 100).round();
    final left = steps
        .where((s) =>
            s.tab != null &&
            (s.state == PrepStepState.started || s.state == PrepStepState.todo))
        .length;
    final ringColor = ready >= 1
        ? AppColors.success
        : ready >= 0.5
            ? AppColors.gold
            : AppColors.coral;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      color: AppColors.navyTint.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AnimatedRing(
                value: ready,
                color: ringColor,
                center: '$pct%',
                size: 62,
                stroke: 7,
                track: const Color(0xFFDDE3EE),
                centerColor: AppColors.navy,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(AppStrings.eventReadyTitle,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy)),
                    const SizedBox(height: 2),
                    Text(
                      left == 0
                          ? AppStrings.eventAllReady
                          : AppStrings.eventItemsLeft(left),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color:
                            left == 0 ? AppColors.success : AppColors.goldText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: _Staged(
                    index: i,
                    builder: (_, t, __) => Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: switch (steps[i].state) {
                            PrepStepState.done => AppColors.success,
                            PrepStepState.started => AppColors.gold,
                            PrepStepState.todo => const Color(0xFFD5D8E0),
                            PrepStepState.skipped => const Color(0xFFEDEFF3),
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (leader != null) ...[
            const SizedBox(height: 12),
            leader!,
          ],
        ],
      ),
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
    return _Staged(
      index: 3,
      duration: 600,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 14),
          child: child,
        ),
      ),
      child: Material(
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
                  const Pulse(
                    minScale: 0.97,
                    maxScale: 1.04,
                    child: EventChip(
                      label: AppStrings.eventPickLeaderShort,
                      icon: Icons.person_add_rounded,
                      color: AppColors.navy,
                    ),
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
      ),
    );
  }
}

/// The leader's initial inside a gold ring that turns slowly.
class _LeaderAvatar extends StatefulWidget {
  const _LeaderAvatar({required this.name});

  final String name;

  @override
  State<_LeaderAvatar> createState() => _LeaderAvatarState();
}

class _LeaderAvatarState extends State<_LeaderAvatar>
    with SingleTickerProviderStateMixin {
  late final _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            RotationTransition(
              turns: _spin,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(colors: [
                    AppColors.gold,
                    AppColors.gold.withValues(alpha: 0.15),
                    AppColors.orange.withValues(alpha: 0.7),
                    AppColors.gold,
                  ]),
                ),
              ),
            ),
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: _PopIn(
                index: 3,
                child: InitialAvatar(
                    name: widget.name, size: 38, color: AppColors.gold),
              ),
            ),
          ],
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
          child: _Staged(
            index: index,
            duration: 900,
            builder: (_, t, __) => CircularProgressIndicator(
              value: ((progress ?? 0) + step.partial).clamp(0.08, 1.0) * t,
              strokeWidth: 3.5,
              strokeCap: StrokeCap.round,
              backgroundColor: AppColors.gold.withValues(alpha: 0.2),
              color: AppColors.gold,
            ),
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
                          if (step.note != null)
                            Text(step.note!,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: started
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: started
                                        ? AppColors.goldText
                                        : AppColors.muted)),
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
    this.onChanged,
    this.today,
  });

  final Event event;
  final EventHubSummary? summary;
  final EventPaymentSummary? payment;
  final void Function(EventHubTab tab) onOpen;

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

  /// Only sets the buses up (on «توزيع الأتوبيسات», not ticking): the setup.
  Future<void> _busSetup() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) =>
          BusSetupScreen(eventId: widget.event.id, canEdit: true),
    ));
    widget.onChanged?.call();
  }

  Future<void> _tripDay() async {
    final session = context.read<SessionController>();
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => TripDayScreen(
        event: widget.event,
        canManageBuses:
            (widget.summary?.canEditBuses ?? false) || session.isAdmin,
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
      isAdmin: session.isAdmin,
      onPickLeader: _pickLeader,
      onTripDay: showTripDay ? _tripDay : null,
      onBuses: canTick
          ? _tripDay
          : (s?.canEditBuses ?? false)
              ? _busSetup
              : null,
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
