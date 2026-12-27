import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/celebration.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/keyboard_open.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../core/widgets/search_field.dart';
import '../../data/models/event.dart';
import '../../data/repositories/event_repository.dart';
import 'event_look.dart';
import 'payment_status.dart' show ProgressRing;

enum _Show { all, on, notYet }

/// «الركوب», the boarding tab of «الأتوبيسات»: every booked child by bus and
/// class, one tap when they get on, and a live «28 من 32 ركبوا». For whoever
/// edits the buses (everyone), a bus leader (their own bus) and a class
/// servant (their own class); the server sends only those children.
class BusBoardingView extends StatefulWidget {
  const BusBoardingView({
    super.key,
    required this.event,
    this.repo = const EventRepository(),
    this.myBus,
    this.classOnly = false,
  });

  final Event event;
  final EventRepository repo;

  /// The number of the bus I lead, if any: the list opens on it. Null or
  /// not among the riders' buses opens on every bus.
  final int? myBus;

  /// The list is my class alone, so «الكل ركب» would be about others too.
  final bool classOnly;

  @override
  State<BusBoardingView> createState() => _BusBoardingViewState();
}

class _BusBoardingViewState extends State<BusBoardingView>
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

  String get _allOn =>
      widget.classOnly ? AppStrings.tripDayMyClassOn : AppStrings.tripDayAllOn;

  /// The bus picked in the chip row; null shows every bus. A rider with no
  /// bus is the key [_noBus].
  int? _bus;
  static const _noBus = -1;

  /// The opening bus is picked once, on the first load; after that the
  /// chips are the servant's.
  bool _openedOnMine = false;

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
    if (!_openedOnMine) {
      _openedOnMine = true;
      final mine = widget.myBus;
      if (mine != null && _buses.contains(mine)) _bus = mine;
    }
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
    // One call for the whole group: quicker on a weak signal, and never
    // half saved.
    final ok = await Ui.runGuarded(context,
        () => widget.repo.setCheckins(widget.event.id, ids.toList(), on));
    if (!mounted) return;
    if (!ok) {
      setState(() => _riders = before);
      return;
    }
    final all = _riders.isNotEmpty && _riders.every((r) => r.checked);
    if (all && !_cheered) {
      _cheered = true;
      Celebration.show(context);
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(_allOn)));
    } else if (!all) {
      _cheered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final inBus = _inBus;
    final on = inBus.where((r) => r.checked).length;
    Tab tab(String key, String label, int n) => Tab(
        child: Text(AppStrings.tripDayTab(label, n),
            key: Key('trip-tab-$key'), maxLines: 1));
    return Column(
      children: [
        HideWithKeyboard(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SizedBox(
            height: 44,
            child: pillTabs(
              controller: _tabs,
              tabs: [
                tab('all', AppStrings.tripDayAll, inBus.length),
                tab('on', AppStrings.tripDayOn, on),
                tab('not-yet', AppStrings.tripDayNotYet, inBus.length - on),
              ],
            ),
          ),
        )),
        Expanded(
          child: AsyncSection<List<TripRider>>(
            key: _sectionKey,
            load: _load,
            builder: (context, _, reload) => _body(),
          ),
        ),
      ],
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
        SearchField(
          controller: _search,
          hint: AppStrings.tripDaySearch,
          dense: false,
          onChanged: (v) => setState(() => _query = v),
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
            _RiderTile(
              key: ValueKey('rider-${entry.value[i].childId}'),
              rider: entry.value[i],
              onTap: () => _set([entry.value[i]], !entry.value[i].checked),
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
            chip(
                b, b == _noBus ? AppStrings.busesNoBus : AppStrings.busName(b)),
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
          ProgressRing(
            value: total == 0 ? 0 : on / total,
            color: done ? AppColors.success : AppColors.gold,
            size: 52,
            stroke: 6,
            child: Text(
              '${total == 0 ? 0 : (on * 100 / total).round()}%',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: PopOnIncrease(
              value: on,
              peak: 1.08,
              child: Text(
                done ? _allOn : AppStrings.tripDayCount(on, total),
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
          const Icon(Icons.directions_bus_rounded,
              color: Colors.white, size: 20),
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
  const _RiderTile({super.key, required this.rider, required this.onTap});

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
