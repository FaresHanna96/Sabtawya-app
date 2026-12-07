import 'dart:async';

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../data/repositories/event_repository.dart';
import '../../state/session_controller.dart';
import 'event_form_screen.dart';
import 'event_look.dart';
import 'event_overview_tab.dart';
import 'event_payments_tab.dart';
import 'event_preps_tab.dart';
import 'event_responsibilities_tab.dart';

export 'add_payment_sheet.dart' show NewPayment, showAddPaymentSheet;
export 'event_payments_tab.dart' show showChildPaymentSheet;

/// An activity's page: a header with the countdown and three progress rings,
/// and a tab for each part of running it. [initialTab] is where it opens,
/// e.g. from a notification.
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({
    super.key,
    required this.event,
    this.initialTab = EventHubTab.overview,
    @visibleForTesting this.overviewBuilder,
    @visibleForTesting this.paymentsBuilder,
    @visibleForTesting this.responsibilitiesBuilder,
    @visibleForTesting this.prepsBuilder,
    @visibleForTesting this.summaryLoader,
    @visibleForTesting this.paymentLoader,
    @visibleForTesting this.eventLoader,
    @visibleForTesting this.today,
  });

  final Event event;
  final EventHubTab initialTab;

  /// Replace a tab's body (tests only).
  final Widget Function(void Function(EventHubTab) open)? overviewBuilder;
  final Widget Function(Event, GlobalKey<EventPaymentsTabState>)?
      paymentsBuilder;
  final Widget Function(Event)? responsibilitiesBuilder;
  final Widget Function(Event, bool canReview)? prepsBuilder;

  /// The activity's numbers (tests replace the database reads).
  final Future<EventHubSummary> Function(Event)? summaryLoader;
  final Future<EventPaymentSummary?> Function(Event)? paymentLoader;
  final Future<Event> Function(Event)? eventLoader;
  final DateTime? today;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen>
    with TickerProviderStateMixin {
  /// The tabs shown, in order.
  static const _tabs = [
    EventHubTab.overview,
    EventHubTab.responsibilities,
    EventHubTab.preps,
    EventHubTab.payments,
  ];

  late final TabController _controller = TabController(
    length: _tabs.length,
    vsync: this,
    initialIndex: _indexOf(widget.initialTab),
  );

  final _paymentsKey = GlobalKey<EventPaymentsTabState>();

  /// 0 = the full header, 1 = shrunk: scrolling a tab down slides the date
  /// line away and turns the big rings into one small row; scrolling back
  /// up (or reaching the top) brings them back.
  late final AnimationController _shrink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.reverse) _shrink.forward();
      if (n.direction == ScrollDirection.forward) _shrink.reverse();
    } else if (n is ScrollUpdateNotification &&
        n.metrics.pixels <= n.metrics.minScrollExtent) {
      _shrink.reverse();
    }
    return false;
  }

  /// The activity as last read: an edit from the pencil replaces it.
  late Event _event = widget.event;
  EventHubSummary? _summary;
  EventPaymentSummary? _payment;

  /// Bumped when jobs or preps change, so the overview reads again.
  int _rev = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final s = await (widget.summaryLoader ??
          (e) => const EventHubRepository().summary(e.id))(_event);
      if (mounted) setState(() => _summary = s);
    } catch (_) {
      // Without it the rings and the steps simply wait.
    }
    try {
      final p = await (widget.paymentLoader ??
          (e) async =>
              (await const EventRepository().paymentSummaries())[e.id])(
        _event,
      );
      if (mounted) setState(() => _payment = p);
    } catch (_) {
      // The money ring is an extra.
    }
  }

  void _changed() {
    setState(() => _rev++);
    unawaited(_load());
  }

  int _indexOf(EventHubTab tab) {
    final i = _tabs.indexOf(tab);
    return i < 0 ? 0 : i;
  }

  void _open(EventHubTab tab) => _controller.animateTo(_indexOf(tab));

  @override
  void dispose() {
    _controller.dispose();
    _shrink.dispose();
    super.dispose();
  }

  static String _label(EventHubTab tab) => switch (tab) {
        EventHubTab.overview => AppStrings.eventTabOverview,
        EventHubTab.responsibilities => AppStrings.eventTabResponsibilities,
        EventHubTab.preps => AppStrings.eventTabPreps,
        EventHubTab.payments => AppStrings.eventTabPayments,
      };

  static IconData _icon(EventHubTab tab) => switch (tab) {
        EventHubTab.overview => Icons.dashboard_rounded,
        EventHubTab.responsibilities => Icons.checklist_rounded,
        EventHubTab.preps => Icons.menu_book_rounded,
        EventHubTab.payments => Icons.payments_rounded,
      };

  bool get _isAdmin => context.read<SessionController?>()?.isAdmin ?? false;
  bool get _iLead => _summary?.iLead ?? false;

  /// The admin, or the leader of this activity: runs everything in it.
  bool get _canManage => _isAdmin || _iLead;

  /// The pencil: the admin and the leader edit the activity's facts.
  Future<void> _edit() async {
    final edited = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => EventFormScreen(event: _event)),
    );
    if (edited != true || !mounted) return;
    try {
      final fresh = await (widget.eventLoader ??
          (e) => const EventRepository().getEvent(e.id))(_event);
      if (mounted) setState(() => _event = fresh);
    } catch (_) {
      // The old facts stay until the page opens again.
    }
    _changed();
  }

  Widget _body(EventHubTab tab) => switch (tab) {
        EventHubTab.responsibilities =>
          widget.responsibilitiesBuilder?.call(_event) ??
              EventResponsibilitiesTab(
                event: _event,
                myId: context.read<SessionController>().profile?.id ?? '',
                isAdmin: _canManage,
                onChanged: _changed,
              ),
        EventHubTab.preps => widget.prepsBuilder?.call(_event, _iLead) ??
            EventPrepsTab(
              event: _event,
              myId: context.read<SessionController>().profile?.id ?? '',
              isAdmin: _canManage,
              canReview: _canManage,
              onChanged: _changed,
            ),
        EventHubTab.payments =>
          widget.paymentsBuilder?.call(_event, _paymentsKey) ??
              EventPaymentsTab(
                key: _paymentsKey,
                event: _event,
                canManage: _canManage,
              ),
        _ => widget.overviewBuilder?.call(_open) ??
            LiveEventOverview(
              key: ValueKey(_rev),
              event: _event,
              summary: _summary,
              payment: _payment,
              onOpen: _open,
              onChanged: _changed,
              today: widget.today,
            ),
      };

  /// The Excel export, offered on the payments tab only.
  Widget _exportAction() => ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_tabs[_controller.index] != EventHubTab.payments) {
            return const SizedBox.shrink();
          }
          final state = _paymentsKey.currentState;
          if (state == null) return const SizedBox.shrink();
          return ValueListenableBuilder<bool>(
            valueListenable: state.exporting,
            builder: (context, busy, _) => IconButton(
              tooltip: AppStrings.exportEvent,
              onPressed: busy ? null : state.export,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.ios_share),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: TabBarView(
          controller: _controller,
          children: [for (final t in _tabs) _body(t)],
        ),
      ),
    );
    return AnimatedBuilder(
      // The tab swipe too: the rings fold away on «الملخص».
      animation: Listenable.merge([_shrink, _controller.animation]),
      child: body,
      builder: (context, body) => _scaffold(body!),
    );
  }

  Widget _scaffold(Widget body) {
    final scale = MediaQuery.textScalerOf(context);
    final e = _event;
    final t = Curves.easeOut.transform(_shrink.value);
    // Grows with large text so nothing under the title is ever clipped.
    final subtitleH = scale.scale(26) * (1 - t);
    // «الملخص» has the same numbers in its checklist, so there the rings
    // fold away; they open again as the other tabs swipe in.
    final o = _onOverview;
    final ringsH = lerpDouble(scale.scale(66), scale.scale(30), t)! * (1 - o);
    final gapH = lerpDouble(10, 6, t)!;
    final headerHeight = subtitleH + 8 * (1 - t) + ringsH + gapH + 56;
    return Scaffold(
      appBar: AppBar(
        title: Hero(
          tag: 'event-title-${e.id}',
          child: Material(
            type: MaterialType.transparency,
            child: Text(
              e.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ),
        actions: [
          _exportAction(),
          if (_canManage)
            IconButton(
              key: const Key('event-edit'),
              tooltip: AppStrings.editEvent,
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(headerHeight),
          child: Column(
            children: [
              // Slides up under the title as it fades.
              SizedBox(
                height: subtitleH,
                child: t >= 1
                    ? null
                    : ClipRect(
                        child: OverflowBox(
                          minHeight: 0,
                          maxHeight: scale.scale(26),
                          alignment: Alignment.bottomCenter,
                          child: Opacity(
                            opacity: 1 - t,
                            child: _subtitle(e),
                          ),
                        ),
                      ),
              ),
              SizedBox(height: 8 * (1 - t)),
              SizedBox(
                height: ringsH,
                child: o >= 1
                    ? null
                    : Opacity(
                        opacity: 1 - o,
                        child: IgnorePointer(
                          ignoring: o > 0.5,
                          child: ClipRect(
                            child: Stack(
                              children: [
                                if (t < 1)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      ignoring: t > 0.5,
                                      child: Opacity(
                                        opacity: (1 - t * 2).clamp(0.0, 1.0),
                                        child: ClipRect(
                                          child: OverflowBox(
                                            minHeight: 0,
                                            maxHeight: scale.scale(66),
                                            alignment: Alignment.topCenter,
                                            child: Transform.scale(
                                              scale: lerpDouble(1, 0.45, t)!,
                                              alignment: Alignment.topCenter,
                                              child: _rings(),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                if (t > 0)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      ignoring: t <= 0.5,
                                      child: Opacity(
                                        opacity:
                                            ((t - 0.5) * 2).clamp(0.0, 1.0),
                                        child: _miniRings(),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
              SizedBox(height: gapH),
              SizedBox(
                height: 56,
                child: pillTabs(
                  controller: _controller,
                  onDark: true,
                  tabs: [
                    for (final t in _tabs)
                      Tab(
                        height: 52,
                        iconMargin: const EdgeInsets.only(bottom: 1),
                        icon: Icon(_icon(t), size: 18),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(_label(t)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: body,
    );
  }

  /// How much «الملخص» is showing, 0..1, following the tab swipe.
  double get _onOverview {
    final i = _tabs.indexOf(EventHubTab.overview);
    if (i < 0) return 0;
    final v = _controller.animation?.value ?? _controller.index.toDouble();
    return (1 - (v - i).abs()).clamp(0.0, 1.0);
  }

  Widget _subtitle(Event e) => SizedBox(
        height: MediaQuery.textScalerOf(context).scale(26),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EventChip(
              label: e.kind.label,
              icon: e.kind.icon,
              color: Colors.white,
              background: Colors.white.withValues(alpha: 0.16),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${eventDateText(e)} • '
                '${eventCountdown(e, today: widget.today)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          ],
        ),
      );

  /// المهام / التحضيرات / الدفع as rings that fill when the page opens; a
  /// tap opens that tab.
  /// The three rings: (label, done, started, total, colour, tab). The
  /// money ring counts everyone who paid anything, as the payments tab's
  /// «بدأ الدفع» + «مسدّد»: the full payers fill it solid, those who started
  /// lighter.
  List<_Ring> get _ringData {
    final s = _summary;
    final p = _payment;
    return [
      (
        AppStrings.eventTabResponsibilities,
        s?.jobsDone ?? 0,
        0,
        s?.jobsTotal ?? 0,
        AppColors.oliveLight,
        EventHubTab.responsibilities
      ),
      (
        AppStrings.eventTabPreps,
        s?.prepsAccepted ?? 0,
        0,
        s?.prepsTotal ?? 0,
        AppColors.sky,
        EventHubTab.preps
      ),
      (
        AppStrings.eventTabPayments,
        p?.paidInFull ?? 0,
        p?.started ?? 0,
        p?.booked ?? 0,
        AppColors.gold,
        EventHubTab.payments
      ),
    ];
  }

  /// The shrunk header: each ring small, with its numbers beside it.
  Widget _miniRings() => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (label, done, started, total, color, tab) in _ringData)
            Tooltip(
              message: label,
              child: InkWell(
                key: ValueKey('mini-ring-${tab.name}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => _open(tab),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedRing(
                        key: ValueKey('mini-$label-$done-$started-$total'),
                        value: total == 0 ? 0 : done / total,
                        partial: total == 0 ? 0 : started / total,
                        color: color,
                        center: '',
                        size: 20,
                        stroke: 3,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        total == 0 ? '–' : '${done + started}/$total',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );

  Widget _rings() {
    Widget ring(_Ring r) {
      final (label, done, started, total, color, tab) = r;
      final value = total == 0 ? 0.0 : done / total;
      return Expanded(
        child: InkWell(
          key: ValueKey('ring-${tab.name}'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => _open(tab),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedRing(
                key: ValueKey('$label-$done-$started-$total'),
                value: value,
                partial: total == 0 ? 0 : started / total,
                color: color,
                center: total == 0 ? '–' : '${done + started}/$total',
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(66),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: [
            for (final r in _ringData) ring(r),
          ],
        ),
      ),
    );
  }
}

typedef _Ring = (String, int, int, int, Color, EventHubTab);
