import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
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
import 'event_payments_view.dart' show EventFilter;
import 'event_preps_tab.dart';
import 'event_responsibilities_tab.dart';

export 'add_payment_sheet.dart' show NewPayment, showAddPaymentSheet;
export 'event_payments_tab.dart' show showChildPaymentSheet;

/// An activity's page: a header with the date and countdown,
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
  final Widget Function(void Function(EventHubTab) open,
      void Function(EventFilter) openPayments)? overviewBuilder;
  final Widget Function(Event, GlobalKey<EventPaymentsTabState>,
      ValueNotifier<EventFilter> filter)? paymentsBuilder;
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
    with SingleTickerProviderStateMixin {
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

  /// What the payments tab shows; the overview's money step sets it.
  final _payFilter = ValueNotifier<EventFilter>(EventFilter.all);

  void _openPayments(EventFilter filter) {
    _payFilter.value = filter;
    _open(EventHubTab.payments);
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
      // Without it the steps simply wait.
    }
    try {
      final p = await (widget.paymentLoader ??
          (e) async =>
              (await const EventRepository().paymentSummaries())[e.id])(
        _event,
      );
      if (mounted) setState(() => _payment = p);
    } catch (_) {
      // The money step is an extra.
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
    _payFilter.dispose();
    super.dispose();
  }

  static String _label(EventHubTab tab, {required bool free}) => switch (tab) {
        EventHubTab.overview => AppStrings.eventTabOverview,
        EventHubTab.responsibilities => AppStrings.eventTabResponsibilities,
        EventHubTab.preps => AppStrings.eventTabPreps,
        EventHubTab.payments =>
          free ? AppStrings.eventTabBooking : AppStrings.eventTabPayments,
      };

  static IconData _icon(EventHubTab tab, {required bool free}) => switch (tab) {
        EventHubTab.overview => Icons.dashboard_rounded,
        EventHubTab.responsibilities => Icons.checklist_rounded,
        EventHubTab.preps => Icons.menu_book_rounded,
        EventHubTab.payments =>
          free ? Icons.event_seat_rounded : Icons.payments_rounded,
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
          widget.paymentsBuilder?.call(_event, _paymentsKey, _payFilter) ??
              EventPaymentsTab(
                key: _paymentsKey,
                event: _event,
                canManage: _canManage,
                filter: _payFilter,
              ),
        _ => widget.overviewBuilder?.call(_open, _openPayments) ??
            LiveEventOverview(
              key: ValueKey(_rev),
              event: _event,
              summary: _summary,
              payment: _payment,
              onOpen: _open,
              onOpenPayments: _openPayments,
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
    return _scaffold(SafeArea(
      child: TabBarView(
        controller: _controller,
        children: [for (final t in _tabs) _body(t)],
      ),
    ));
  }

  Widget _scaffold(Widget body) {
    final scale = MediaQuery.textScalerOf(context);
    final e = _event;
    // Grows with large text so nothing under the title is ever clipped.
    final subtitleH = scale.scale(26);
    final headerHeight = subtitleH + 10 + 56;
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
              tooltip: AppStrings.editEvent(e.kind.theLabel),
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(headerHeight),
          child: Column(
            children: [
              SizedBox(height: subtitleH, child: _subtitle(e)),
              const SizedBox(height: 10),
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
                        icon: Icon(_icon(t, free: e.cost <= 0), size: 18),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(_label(t, free: e.cost <= 0)),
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
}
