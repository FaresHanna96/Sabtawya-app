import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_repository.dart';
import '../../state/session_controller.dart';
import '../../data/repositories/event_hub_repository.dart';
import 'event_leader_sheet.dart';
import 'event_rsvp_card.dart';

/// The first tab: what the activity is, what waits for me, and how its jobs,
/// preps and money stand. Each card opens its tab.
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
  });

  final Event event;

  /// Null until jobs and preps exist (or while they are loading): their cards
  /// are simply not shown.
  final EventHubSummary? summary;

  /// Null when the money could not be read.
  final EventPaymentSummary? payment;
  final void Function(EventHubTab tab) onOpen;

  /// «جاي معانا؟».
  final Widget? rsvp;
  final bool isAdmin;

  /// Admin: opens the leader picker.
  final VoidCallback? onPickLeader;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final p = payment;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        if (s != null && (isAdmin || s.leaderName != null)) _leaderRow(s),
        if (s != null && !isAdmin && s.needsMe) _mine(s),
        if (s != null && (isAdmin || s.iLead) && s.needsAdmin) _attention(s),
        if (event.paymentDeadline != null) _deadlineRow(p),
        if (s != null || p != null)
          GridView(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              // Grows with large text so the numbers never overflow.
              mainAxisExtent: MediaQuery.textScalerOf(context).scale(112),
            ),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              if (s != null)
                _StatCard(
                  label: AppStrings.eventTabResponsibilities,
                  value: '${s.jobsDone} / ${s.jobsTotal}',
                  fraction: s.jobsTotal == 0 ? 0 : s.jobsDone / s.jobsTotal,
                  tint: AppColors.oliveTint,
                  bar: AppColors.olive,
                  onTap: () => onOpen(EventHubTab.responsibilities),
                ),
              if (s != null)
                _StatCard(
                  label: AppStrings.eventTabPreps,
                  value: '${s.prepsAccepted} / ${s.prepsTotal}',
                  fraction:
                      s.prepsTotal == 0 ? 0 : s.prepsAccepted / s.prepsTotal,
                  tint: AppColors.skyTint,
                  bar: AppColors.sky,
                  onTap: () => onOpen(EventHubTab.preps),
                ),
              if (p != null)
                _StatCard(
                  label: AppStrings.eventTabPayments,
                  value:
                      '${p.collected.toStringAsFixed(0)} / ${p.expected.toStringAsFixed(0)}',
                  fraction: p.expected <= 0 ? 0 : p.collected / p.expected,
                  tint: AppColors.goldTint,
                  bar: AppColors.gold,
                  onTap: () => onOpen(EventHubTab.payments),
                ),
              if (p != null)
                _StatCard(
                  label: AppStrings.eventBooked,
                  value: '${p.booked - p.unpaid} / ${p.booked}',
                  fraction: p.booked == 0 ? 0 : (p.booked - p.unpaid) / p.booked,
                  tint: AppColors.navyTint,
                  bar: AppColors.navy,
                  onTap: () => onOpen(EventHubTab.payments),
                ),
            ],
          ),
        if (rsvp != null) ...[const SizedBox(height: 12), rsvp!],
        if ((event.description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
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
          ),
        ],
      ],
    );
  }

  Widget _deadlineRow(EventPaymentSummary? p) {
    final day = event.paymentDeadline!;
    final today = AppDateUtils.dateOnly(DateTime.now());
    final overdue = day.isBefore(today) && (p?.unpaid ?? 0) > 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.event_busy_rounded,
                color: overdue ? AppColors.danger : AppColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${AppStrings.paymentDeadline}: ${AppDateUtils.formatDate(day)}',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            if (overdue)
              const Text(AppStrings.paymentOverdue,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.danger)),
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
                        style:
                            TextStyle(fontSize: 12, color: AppColors.muted)),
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

  Widget _box(String title, List<String> lines, EventHubTab tab) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.goldTint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: InkWell(
          onTap: () => onOpen(tab),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.warningText)),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('• $l', style: const TextStyle(fontSize: 13)),
                ),
            ],
          ),
        ),
      );

  Widget _mine(EventHubSummary s) => _box(
        AppStrings.eventOverviewMine,
        [
          if (s.myOpenJobs > 0) AppStrings.myOpenJobs(s.myOpenJobs),
          if (s.myPrepsTodo > 0) AppStrings.myPrepsTodo(s.myPrepsTodo),
          if (s.myPrepsReturned > 0)
            AppStrings.myPrepsReturned(s.myPrepsReturned),
        ],
        s.myPrepsTodo + s.myPrepsReturned > 0 && s.myOpenJobs == 0
            ? EventHubTab.preps
            : EventHubTab.responsibilities,
      );

  Widget _attention(EventHubSummary s) => _box(
        AppStrings.eventOverviewAttention,
        [
          if (s.prepsPending > 0) AppStrings.prepsToReview(s.prepsPending),
          if (s.jobsUnassigned > 0) AppStrings.jobsUnassigned(s.jobsUnassigned),
        ],
        s.prepsPending > 0 ? EventHubTab.preps : EventHubTab.responsibilities,
      );
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.fraction,
    required this.tint,
    required this.bar,
    required this.onTap,
  });

  final String label;
  final String value;
  final double fraction;
  final Color tint;
  final Color bar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: tint,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.muted)),
                Text(value,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fraction.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: Colors.black12,
                    color: bar,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// The overview with its own data: the money from the activities list, «جاي
/// معانا؟», and (once jobs and preps exist) their summary.
class LiveEventOverview extends StatefulWidget {
  const LiveEventOverview({
    super.key,
    required this.event,
    required this.onOpen,
  });

  final Event event;
  final void Function(EventHubTab tab) onOpen;

  @override
  State<LiveEventOverview> createState() => _LiveEventOverviewState();
}

class _LiveEventOverviewState extends State<LiveEventOverview> {
  EventPaymentSummary? _payment;
  EventHubSummary? _summary;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final all = await const EventRepository().paymentSummaries();
      if (mounted) setState(() => _payment = all[widget.event.id]);
    } catch (_) {
      // The money card is an extra; never block the overview.
    }
    try {
      final s = await const EventHubRepository().summary(widget.event.id);
      if (mounted) setState(() => _summary = s);
    } catch (_) {
      // Jobs and preps are extras here too.
    }
  }

  Future<void> _pickLeader() async {
    final changed = await showLeaderPicker(
      context,
      eventId: widget.event.id,
      currentId: _summary?.leaderId,
      repo: const EventHubRepository(),
    );
    if (changed) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionController>();
    return EventOverviewTab(
      event: widget.event,
      summary: _summary,
      payment: _payment,
      onOpen: widget.onOpen,
      isAdmin: session.isAdmin,
      onPickLeader: _pickLeader,
      rsvp: EventRsvpCard.of(
        widget.event.id,
        seesEveryone: session.canAskEvents,
        asksClass: !session.asksAllServants,
      ),
    );
  }
}
