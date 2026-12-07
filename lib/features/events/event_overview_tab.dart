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
import 'event_look.dart';
import 'event_rsvp_card.dart';
import 'trip_day_screen.dart';

/// Where one step of getting an activity ready stands.
enum PrepStepState { done, now, later, skipped }

/// One step of «خطوات التجهيز».
typedef PrepStep = ({
  String label,
  PrepStepState state,
  String? note,
  EventHubTab? tab,
});

/// The five steps, worked out from the numbers we already have. The first
/// step not done is «now».
List<PrepStep> prepSteps(
  Event event,
  EventHubSummary? s,
  EventPaymentSummary? p, {
  DateTime? today,
}) {
  final days = daysUntil(event.endDate, today: today);
  final raw = <(String, bool?, String?, EventHubTab?)>[
    // (label, done? (null = not needed), note, tab)
    (
      AppStrings.eventStepLeader,
      s?.leaderId != null,
      s?.leaderName,
      EventHubTab.overview,
    ),
    (
      AppStrings.eventStepJobs,
      s == null || s.jobsTotal == 0
          ? false
          : s.jobsUnassigned == 0 && s.jobsDone == s.jobsTotal,
      s == null || s.jobsTotal == 0
          ? null
          : AppStrings.eventStepCount(s.jobsDone, s.jobsTotal),
      EventHubTab.responsibilities,
    ),
    (
      AppStrings.eventStepPreps,
      s == null || s.prepsTotal == 0 ? null : s.prepsAccepted == s.prepsTotal,
      s == null || s.prepsTotal == 0
          ? AppStrings.eventStepNotNeeded
          : AppStrings.eventStepCount(s.prepsAccepted, s.prepsTotal),
      EventHubTab.preps,
    ),
    (
      AppStrings.eventStepMoney,
      p == null || p.booked == 0 ? false : p.allPaid,
      p == null || p.booked == 0
          ? null
          // As the money ring: paid in full or started.
          : AppStrings.eventStepCount(p.paidSomething, p.booked),
      EventHubTab.payments,
    ),
    (
      AppStrings.eventStepDay,
      days < 0,
      eventCountdown(event, today: today),
      null,
    ),
  ];
  var nowGiven = false;
  final steps = <PrepStep>[];
  for (final (label, done, note, tab) in raw) {
    final PrepStepState state;
    if (done == null) {
      state = PrepStepState.skipped;
    } else if (done) {
      state = PrepStepState.done;
    } else if (nowGiven) {
      state = PrepStepState.later;
    } else {
      nowGiven = true;
      state = PrepStepState.now;
    }
    steps.add((label: label, state: state, note: note, tab: tab));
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
        if (waiting.isNotEmpty) item(_waitingBanner(waiting)),
        if (_hasFacts) item(_facts(s)),
        item(_steps(context, s, p)),
        if (s != null && (isAdmin || s.leaderName != null)) item(_leaderRow(s)),
        if (rsvp != null) ...[item(rsvp!), const SizedBox(height: 12)],
        if ((event.description ?? '').trim().isNotEmpty) item(_about()),
      ],
    );
  }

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
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(14, 12, 14, 4),
              child: Row(
                children: [
                  Icon(Icons.notifications_active_rounded,
                      size: 20, color: AppColors.goldText),
                  SizedBox(width: 8),
                  Text(
                    AppStrings.waitingOnYou,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.goldText),
                  ),
                ],
              ),
            ),
            for (final (text, tab) in lines)
              InkWell(
                onTap: () => onOpen(tab),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(42, 8, 14, 8),
                  child: Row(
                    children: [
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
            const SizedBox(height: 4),
          ],
        ),
      );

  Widget _facts(EventHubSummary? s) {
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
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(
          children: [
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
                          Icon(Icons.map_rounded,
                              size: 18, color: AppColors.navy),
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
                  color: AppColors.readable(booked >= event.capacity!
                      ? AppColors.coral
                      : AppColors.olive),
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
                        label: AppStrings.paymentOverdue,
                        color: AppColors.danger)
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  Widget _steps(
      BuildContext context, EventHubSummary? s, EventPaymentSummary? p) {
    final steps = prepSteps(event, s, p, today: today);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(AppStrings.eventStepsTitle,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy)),
            const SizedBox(height: 6),
            for (var i = 0; i < steps.length; i++)
              _StepRow(
                step: steps[i],
                last: i == steps.length - 1,
                onTap: steps[i].tab == null
                    ? null
                    : steps[i].tab == EventHubTab.overview
                        ? (isAdmin ? onPickLeader : null)
                        : () => onOpen(steps[i].tab!),
              ),
          ],
        ),
      ),
    );
  }

  Widget _leaderRow(EventHubSummary s) {
    final name = s.leaderName;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: isAdmin ? onPickLeader : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.star_rounded, color: AppColors.gold),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(AppStrings.eventLeader,
                        style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    Text(
                      name ?? AppStrings.eventNoLeader,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: name == null ? AppColors.muted : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (isAdmin)
                const Icon(Icons.edit_outlined,
                    size: 18, color: AppColors.muted),
            ],
          ),
        ),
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

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.last, this.onTap});

  final PrepStep step;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (step.state) {
      PrepStepState.done => (
          AppColors.successTint,
          AppColors.success,
          Icons.check_rounded
        ),
      PrepStepState.now => (
          AppColors.goldTint,
          AppColors.goldText,
          Icons.more_horiz_rounded
        ),
      PrepStepState.later => (
          const Color(0xFFF0F1F5),
          AppColors.muted,
          Icons.circle_outlined
        ),
      PrepStepState.skipped => (
          const Color(0xFFF0F1F5),
          AppColors.muted,
          Icons.remove_rounded
        ),
    };
    final dot = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: step.state == PrepStepState.now
            ? Border.all(color: AppColors.gold, width: 2)
            : null,
      ),
      child: Icon(icon, size: 16, color: fg),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                step.state == PrepStepState.now ? Pulse(child: dot) : dot,
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: step.state == PrepStepState.done
                          ? AppColors.success.withValues(alpha: 0.4)
                          : const Color(0xFFE3E5EC),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3, bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        step.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: step.state == PrepStepState.now
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: step.state == PrepStepState.later ||
                                  step.state == PrepStepState.skipped
                              ? AppColors.muted
                              : null,
                        ),
                      ),
                    ),
                    if (step.note != null)
                      Text(step.note!,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted)),
                    if (onTap != null)
                      const Icon(Icons.chevron_left_rounded,
                          size: 18, color: AppColors.muted),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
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

  Future<void> _tripDay() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => TripDayScreen(event: widget.event),
    ));
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionController>();
    final s = widget.summary;
    final canTick = (s?.canCheckIn ?? false) || session.isAdmin;
    final showTripDay = canTick &&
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
