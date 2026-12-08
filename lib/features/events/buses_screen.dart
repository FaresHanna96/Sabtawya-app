import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../data/repositories/event_repository.dart';
import 'event_buses_card.dart';
import 'event_look.dart';
import 'trip_day_screen.dart';

/// The two parts of «الأتوبيسات».
enum BusTab { plan, boarding }

/// «التوزيع» for everyone who opens the screen; «الركوب» for whoever ticks.
List<BusTab> busTabs({required bool canTick}) =>
    canTick ? const [BusTab.plan, BusTab.boarding] : const [BusTab.plan];

/// «الركوب» on the days of the trip (a day either side), when it is there;
/// «التوزيع» otherwise.
BusTab openingBusTab(List<BusTab> tabs, Event event, {DateTime? today}) =>
    tabs.contains(BusTab.boarding) &&
            isTripDayWindow(event.eventDate, until: event.endDate, today: today)
        ? BusTab.boarding
        : BusTab.plan;

/// The number of the bus [myId] leads, if any.
int? myBusNumber(EventBusPlan plan, String? myId) {
  if (myId == null) return null;
  for (final b in plan.buses) {
    if (b.leaderId == myId) return b.number;
  }
  return null;
}

/// «الأتوبيسات»: one place for an activity's buses. «التوزيع» sets them up
/// (count, classes, bus leaders, helpers); «الركوب» is the boarding list.
class BusesScreen extends StatefulWidget {
  const BusesScreen({
    super.key,
    required this.event,
    required this.canEdit,
    required this.canTick,
    required this.canPickHelpers,
    this.initialTab,
    this.myId,
    this.hubRepo = const EventHubRepository(),
    this.repo = const EventRepository(),
    this.today,
  });

  final Event event;

  /// The admin, the trip's leader or a helper: changes the buses.
  final bool canEdit;

  /// Ticks children on: whoever edits, or a bus leader (their own bus).
  final bool canTick;

  /// The admin or the trip's leader: chooses the helpers.
  final bool canPickHelpers;

  /// Where it opens; null picks by the date.
  final BusTab? initialTab;

  /// The servant looking: «الركوب» opens on the bus they lead.
  final String? myId;
  final EventHubRepository hubRepo;
  final EventRepository repo;
  final DateTime? today;

  @override
  State<BusesScreen> createState() => _BusesScreenState();
}

class _BusesScreenState extends State<BusesScreen>
    with SingleTickerProviderStateMixin {
  late final List<BusTab> _tabs = busTabs(canTick: widget.canTick);

  late final TabController _controller = TabController(
    length: _tabs.length,
    vsync: this,
    initialIndex: _tabs.indexOf(
      _tabs.contains(widget.initialTab)
          ? widget.initialTab!
          : openingBusTab(_tabs, widget.event, today: widget.today),
    ),
  );

  /// Read only when «الركوب» is built, and only once.
  late final Future<int?> _myBus = widget.myId == null
      ? Future.value(null)
      : widget.hubRepo
          .buses(widget.event.id)
          .then<int?>((plan) => myBusNumber(plan, widget.myId))
          // Not knowing my bus just opens on every bus.
          .catchError((Object _) => null);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _body(BusTab tab) => switch (tab) {
        BusTab.plan => ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              EventBusesCard(
                eventId: widget.event.id,
                canEdit: widget.canEdit,
                canPickHelpers: widget.canPickHelpers,
                repo: widget.hubRepo,
              ),
            ],
          ),
        BusTab.boarding => BusBoardingView(
            event: widget.event, repo: widget.repo, myBus: _myBus),
      };

  @override
  Widget build(BuildContext context) {
    final two = _tabs.length > 1;
    final titleH = MediaQuery.textScalerOf(context).scale(22);
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.busesScreenTitle),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(titleH + (two ? 56 : 8)),
          child: Column(
            children: [
              SizedBox(
                height: titleH,
                child: Text(
                  widget.event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              if (two)
                SizedBox(
                  height: 48,
                  child: pillTabs(
                    controller: _controller,
                    onDark: true,
                    tabs: const [
                      Tab(text: AppStrings.busesTabPlan),
                      Tab(text: AppStrings.busesTabBoarding),
                    ],
                  ),
                )
              else
                const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: two
            ? TabBarView(
                controller: _controller,
                children: [for (final t in _tabs) _body(t)],
              )
            : _body(_tabs.single),
      ),
    );
  }
}
