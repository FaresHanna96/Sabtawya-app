import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/celebration.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../data/models/event.dart';
import '../../data/repositories/event_repository.dart';
import 'event_buses_card.dart';
import 'event_look.dart';

enum _Show { all, on, notYet }

/// The trip day: every booked child by class, one tap when they get on the
/// bus, and a live «28 من 32 ركبوا». For the admin, the leader and the
/// servants going.
class TripDayScreen extends StatefulWidget {
  const TripDayScreen({
    super.key,
    required this.event,
    this.repo = const EventRepository(),
    this.canManageBuses = false,
  });

  final Event event;

  /// Shows «توزيع الأتوبيسات» in the bar: the admin, the leader, and the
  /// servants on the bus job.
  final bool canManageBuses;
  final EventRepository repo;

  @override
  State<TripDayScreen> createState() => _TripDayScreenState();
}

class _TripDayScreenState extends State<TripDayScreen>
    with SingleTickerProviderStateMixin {
  final _sectionKey = GlobalKey<AsyncSectionState<List<TripRider>>>();
  late final TabController _tabs = TabController(length: 3, vsync: this)
    ..addListener(() {
      if (!_tabs.indexIsChanging) setState(() {});
    });
  final _search = TextEditingController();
  String _query = '';

  /// The list as ticked on this phone (updated at once, saved behind).
  List<TripRider> _riders = const [];
  bool _cheered = false;

  /// The bus picked in the chip row; null shows every bus. A rider with no
  /// bus is the key [_noBus].
  int? _bus;
  static const _noBus = -1;

  /// The riders of the picked bus (all of them when none is picked).
  List<TripRider> get _inBus => _bus == null
      ? _riders
      : [
          for (final r in _riders)
            if ((r.busNumber ?? _noBus) == _bus) r
        ];

  /// The trip's buses in order, «من غير أتوبيس» last.
  List<int> get _buses {
    final set = {for (final r in _riders) r.busNumber ?? _noBus};
    return set.toList()
      ..sort((a, b) => a == _noBus ? 1 : (b == _noBus ? -1 : a.compareTo(b)));
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<List<TripRider>> _load() async {
    final list = await widget.repo.checkins(widget.event.id);
    _riders = list;
    _cheered = list.isNotEmpty && list.every((r) => r.checked);
    if (_bus != null && !_buses.contains(_bus)) _bus = null;
    // The tab counts live in the app bar, outside the loaded section.
    if (mounted) setState(() {});
    return list;
  }

  Future<void> _set(Iterable<TripRider> who, bool on) async {
    final ids = {
      for (final r in who)
        if (r.checked != on) r.childId
    };
    if (ids.isEmpty) return;
    on ? Haptics.success() : Haptics.select();
    final before = _riders;
    setState(() {
      _riders = [
        for (final r in _riders) ids.contains(r.childId) ? r.withChecked(on) : r
      ];
    });
    final ok = await Ui.runGuarded(context, () async {
      for (final id in ids) {
        await widget.repo.setCheckin(widget.event.id, id, on);
      }
    });
    if (!mounted) return;
    if (!ok) {
      setState(() => _riders = before);
      return;
    }
    final all = _riders.isNotEmpty && _riders.every((r) => r.checked);
    if (all && !_cheered) {
      _cheered = true;
      Celebration.show(context);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text(AppStrings.tripDayAllOn)));
    } else if (!all) {
      _cheered = false;
    }
  }

  /// Opens the bus setup; the list follows it when back.
  Future<void> _manageBuses() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) =>
          BusSetupScreen(eventId: widget.event.id, canEdit: true),
    ));
    if (mounted) await _sectionKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final inBus = _inBus;
    final on = inBus.where((r) => r.checked).length;
    Tab tab(String key, String label, int n) => Tab(
        child: Text(AppStrings.tripDayTab(label, n),
            key: Key('trip-tab-$key'), maxLines: 1));
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.tripDayTitle),
        actions: [
          if (widget.canManageBuses)
            IconButton(
              key: const Key('manage-buses'),
              tooltip: AppStrings.busesTitle,
              icon: const Icon(Icons.directions_bus_rounded),
              onPressed: _manageBuses,
            ),
        ],
        bottom: PreferredSize(
          preferredSize:
              Size.fromHeight(MediaQuery.textScalerOf(context).scale(30) + 52),
          child: Column(
            children: [
              Text(
                widget.event.title,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 48,
                child: pillTabs(
                  controller: _tabs,
                  onDark: true,
                  tabs: [
                    tab('all', AppStrings.tripDayAll, inBus.length),
                    tab('on', AppStrings.tripDayOn, on),
                    tab('not-yet', AppStrings.tripDayNotYet,
                        inBus.length - on),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: AsyncSection<List<TripRider>>(
          key: _sectionKey,
          load: _load,
          builder: (context, _, reload) => _body(),
        ),
      ),
    );
  }

  Widget _body() {
    if (_riders.isEmpty) {
      return ListView(children: const [
        SizedBox(height: 40),
        EmptyState(
          illustration: IllustrationKind.events,
          title: AppStrings.tripDayEmpty,
          body: AppStrings.tripDayEmptyBody,
        ),
      ]);
    }
    final show = _Show.values[_tabs.index];
    final q = _query.trim();
    final buses = _buses;
    final shown = [
      for (final r in _inBus)
        if ((q.isEmpty || r.childName.contains(q)) &&
            switch (show) {
              _Show.all => true,
              _Show.on => r.checked,
              _Show.notYet => !r.checked,
            })
          r
    ];
    // By bus (when the trip has buses), then by class, in the server's order.
    final hasBuses = _riders.any((r) => r.busNumber != null);
    final byClass = <(int?, String), List<TripRider>>{};
    for (final r in shown) {
      byClass.putIfAbsent((r.busNumber, r.className), () => []).add(r);
    }
    int? lastBus = -1;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (buses.length > 1) ...[
          _busChips(buses),
          const SizedBox(height: 12),
        ],
        _counter(),
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: AppStrings.tripDaySearch,
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 6),
        const Text(AppStrings.tripDayHint,
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        for (final entry in byClass.entries) ...[
          if (hasBuses && entry.key.$1 != lastBus) ...[
            const SizedBox(height: 18),
            _busHeader(lastBus = entry.key.$1),
          ],
          const SizedBox(height: 14),
          _classHeader(entry.key.$2, entry.value),
          const SizedBox(height: 6),
          for (var i = 0; i < entry.value.length; i++)
            FadeSlideIn(
              key: ValueKey('rider-${entry.value[i].childId}'),
              index: i,
              child: _RiderTile(
                rider: entry.value[i],
                onTap: () => _set([entry.value[i]], !entry.value[i].checked),
              ),
            ),
        ],
      ],
    );
  }

  /// One chip per bus, so a servant can keep to their own bus.
  Widget _busChips(List<int> buses) {
    Widget chip(int? bus, String label) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: ChoiceChip(
            key: Key('bus-chip-${bus ?? 'all'}'),
            label: Text(label),
            selected: _bus == bus,
            onSelected: (_) {
              Haptics.select();
              setState(() => _bus = bus);
            },
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip(null, AppStrings.tripDayAllBuses),
          for (final b in buses)
            chip(b, b == _noBus ? AppStrings.busesNoBus : AppStrings.busName(b)),
        ],
      ),
    );
  }

  Widget _counter() {
    final riders = _inBus;
    final total = riders.length;
    final on = riders.where((r) => r.checked).length;
    final done = on == total;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: done ? AppColors.successTint : AppColors.goldTint,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          AnimatedRing(
            value: total == 0 ? 0 : on / total,
            color: done ? AppColors.success : AppColors.gold,
            track: Colors.black12,
            centerColor: AppColors.navy,
            center: '${total == 0 ? 0 : (on * 100 / total).round()}%',
            size: 52,
            stroke: 6,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: PopOnIncrease(
              value: on,
              peak: 1.08,
              child: Text(
                done
                    ? AppStrings.tripDayAllOn
                    : AppStrings.tripDayCount(on, total),
                key: const ValueKey('trip-count'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: done ? AppColors.success : AppColors.navy,
                ),
              ),
            ),
          ),
          const Icon(Icons.directions_bus_rounded,
              size: 30, color: AppColors.navy),
        ],
      ),
    );
  }

  Widget _busHeader(int? bus) {
    final riders = [
      for (final r in _riders)
        if (r.busNumber == bus) r
    ];
    final on = riders.where((r) => r.checked).length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.directions_bus_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              bus == null ? AppStrings.busesNoBus : AppStrings.busName(bus),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800),
            ),
          ),
          Text('$on/${riders.length}',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _classHeader(String name, List<TripRider> riders) {
    final allOn = riders.every((r) => r.checked);
    final on = riders.where((r) => r.checked).length;
    return Row(
      children: [
        Expanded(
          child: Text(
            '$name  ($on/${riders.length})',
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.navy),
          ),
        ),
        TextButton.icon(
          onPressed: () => _set(riders, !allOn),
          icon: Icon(allOn ? Icons.undo_rounded : Icons.done_all_rounded,
              size: 18),
          label: Text(
              allOn ? AppStrings.tripDayNotYet : AppStrings.tripDayAllClass),
        ),
      ],
    );
  }
}

class _RiderTile extends StatelessWidget {
  const _RiderTile({required this.rider, required this.onTap});

  final TripRider rider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = rider.checked;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Bounce(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: on ? AppColors.successTint : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: on
                  ? AppColors.success.withValues(alpha: 0.5)
                  : const Color(0xFFE9EAF0),
            ),
          ),
          child: Row(
            children: [
              InitialAvatar(
                  name: rider.childName,
                  color: on ? AppColors.success : AppColors.navy),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  rider.childName,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: on ? AppColors.success : null,
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, a) =>
                    ScaleTransition(scale: a, child: child),
                child: Container(
                  key: ValueKey(on),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: on ? AppColors.success : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: on ? AppColors.success : AppColors.muted,
                      width: 2,
                    ),
                  ),
                  child: on
                      ? const Icon(Icons.check_rounded,
                          color: Colors.white, size: 22)
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
