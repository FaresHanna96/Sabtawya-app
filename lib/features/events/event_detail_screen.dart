import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../state/session_controller.dart';
import 'event_overview_tab.dart';
import 'event_payments_tab.dart';
import 'event_preps_tab.dart';
import 'event_responsibilities_tab.dart';

export 'add_payment_sheet.dart' show NewPayment, showAddPaymentSheet;
export 'event_payments_tab.dart' show showChildPaymentSheet;

/// An activity's page: a hub with a tab for each part of running it
/// (overview, and the money). [initialTab] is where it opens, e.g. from a
/// notification.
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({
    super.key,
    required this.event,
    this.initialTab = EventHubTab.overview,
    @visibleForTesting this.overviewBuilder,
    @visibleForTesting this.paymentsBuilder,
    @visibleForTesting this.responsibilitiesBuilder,
    @visibleForTesting this.prepsBuilder,
    @visibleForTesting this.leaderLoader,
  });

  final Event event;
  final EventHubTab initialTab;

  /// Replace a tab's body (tests only).
  final Widget Function(void Function(EventHubTab) open)? overviewBuilder;
  final Widget Function(Event, GlobalKey<EventPaymentsTabState>)?
      paymentsBuilder;
  final Widget Function(Event)? responsibilitiesBuilder;
  final Widget Function(Event, bool canReview)? prepsBuilder;

  /// Whether the viewer leads the activity (tests replace the database read).
  final Future<bool> Function(Event)? leaderLoader;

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

  /// The activity's leader may review its preps like the admin.
  bool _iLead = false;

  @override
  void initState() {
    super.initState();
    _loadLeader();
  }

  Future<void> _loadLeader() async {
    try {
      final lead = await (widget.leaderLoader ??
          (e) async => (await const EventHubRepository().summary(e.id)).iLead)(
        widget.event,
      );
      if (mounted && lead != _iLead) setState(() => _iLead = lead);
    } catch (_) {
      // Without it the viewer simply reviews nothing.
    }
  }

  int _indexOf(EventHubTab tab) {
    final i = _tabs.indexOf(tab);
    return i < 0 ? 0 : i;
  }

  void _open(EventHubTab tab) => _controller.animateTo(_indexOf(tab));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static String _label(EventHubTab tab) => switch (tab) {
        EventHubTab.overview => AppStrings.eventTabOverview,
        EventHubTab.responsibilities => AppStrings.eventTabResponsibilities,
        EventHubTab.preps => AppStrings.eventTabPreps,
        EventHubTab.payments => AppStrings.eventTabPayments,
      };

  /// Bumped when jobs change, so the overview reads its numbers again.
  int _rev = 0;

  bool get _isAdmin => context.read<SessionController>().isAdmin;

  Widget _body(EventHubTab tab) => switch (tab) {
        EventHubTab.responsibilities => widget.responsibilitiesBuilder
                ?.call(widget.event) ??
            EventResponsibilitiesTab(
            event: widget.event,
            myId: context.read<SessionController>().profile?.id ?? '',
            isAdmin: context.read<SessionController>().isAdmin,
            onChanged: () => setState(() => _rev++),
          ),
        EventHubTab.preps => widget.prepsBuilder
                ?.call(widget.event, _iLead) ??
            EventPrepsTab(
              event: widget.event,
              myId: context.read<SessionController>().profile?.id ?? '',
              isAdmin: _isAdmin,
              canReview: _iLead || _isAdmin,
              onChanged: () => setState(() => _rev++),
            ),
        EventHubTab.payments => widget.paymentsBuilder
                ?.call(widget.event, _paymentsKey) ??
            EventPaymentsTab(key: _paymentsKey, event: widget.event),
        _ => widget.overviewBuilder?.call(_open) ??
            LiveEventOverview(
              key: ValueKey(_rev),
              event: widget.event,
              onOpen: _open,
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
    return Scaffold(
      appBar: AppBar(
        title: Hero(
          tag: 'event-title-${widget.event.id}',
          child: Material(
            type: MaterialType.transparency,
            child: Text(
              widget.event.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        actions: [_exportAction()],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(72),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  AppDateUtils.formatDate(widget.event.eventDate),
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              TabBar(
                controller: _controller,
                indicatorColor: AppColors.gold,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                labelStyle:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                tabs: [for (final t in _tabs) Tab(text: _label(t))],
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _controller,
          children: [for (final t in _tabs) _body(t)],
        ),
      ),
    );
  }
}
