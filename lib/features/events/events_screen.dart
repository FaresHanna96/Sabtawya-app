import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../data/repositories/event_repository.dart';
import '../../state/session_controller.dart';
import 'event_cards.dart';
import 'event_detail_screen.dart';
import 'event_form_screen.dart';

export 'event_cards.dart' show EventMoneyBadge;

/// Which activities the list shows.
enum EventsView { upcoming, past, mine }

/// Splits [events] for [view]: coming ones nearest first, past ones latest
/// first, and «بتاعتي» those I lead, go to or have something in.
List<Event> eventsFor(
  EventsView view,
  List<Event> events, {
  Map<String, EventHubSummary> hub = const {},
  String query = '',
  DateTime? today,
}) {
  final day = AppDateUtils.dateOnly(today ?? DateTime.now());
  // A conference stays with the coming ones until its last day is over.
  bool coming(Event e) => !AppDateUtils.dateOnly(e.endDate).isBefore(day);
  final q = query.trim();
  final matching = [
    for (final e in events)
      if (q.isEmpty || e.title.contains(q) || (e.place ?? '').contains(q)) e,
  ];
  final list = switch (view) {
    EventsView.upcoming => [
        for (final e in matching)
          if (coming(e)) e
      ],
    EventsView.past => [
        for (final e in matching)
          if (!coming(e)) e
      ],
    EventsView.mine => [
        for (final e in matching)
          if (hub[e.id]?.involvesMe ?? false) e
      ],
  };
  if (view == EventsView.past) {
    list.sort((a, b) => b.eventDate.compareTo(a.eventDate));
  } else {
    list.sort((a, b) => a.eventDate.compareTo(b.eventDate));
  }
  return list;
}

class EventsScreen extends StatefulWidget {
  const EventsScreen({
    super.key,
    @visibleForTesting this.loader,
    @visibleForTesting this.today,
    @visibleForTesting this.hubLoader,
  });

  /// Replaces the hub numbers' read (tests only), so they can arrive late.
  final Future<Map<String, EventHubSummary>> Function()? hubLoader;

  /// Replaces the database reads (tests only): the events, their money and
  /// their hub numbers.
  final Future<
          (
            List<Event>,
            Map<String, EventPaymentSummary>,
            Map<String, EventHubSummary>
          )>
      Function()? loader;
  final DateTime? today;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen>
    with SingleTickerProviderStateMixin {
  static const _repository = EventRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<List<Event>>>();
  late final TabController _tabs =
      TabController(length: EventsView.values.length, vsync: this)
        ..addListener(() {
          if (!_tabs.indexIsChanging) setState(() {});
        });
  final _fabShown = ValueNotifier(true);
  final _search = TextEditingController();
  String _query = '';

  /// Money per activity; arrives after the list and fills the badges in. An
  /// activity with no entry (or a failed load) shows its cost as before.
  Map<String, EventPaymentSummary> _summaries = const {};
  Map<String, EventHubSummary> _hub = const {};

  /// The hub numbers came back (or failed): until then «بتاعتي» waits
  /// instead of saying there is nothing of mine.
  bool _hubLoaded = false;

  @override
  void dispose() {
    _tabs.dispose();
    _fabShown.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<List<Event>> _load() async {
    final fake = widget.loader;
    if (fake != null) {
      final (events, money, hub) = await fake();
      _summaries = money;
      if (widget.hubLoader == null) {
        _hub = hub;
        _hubLoaded = true;
      } else {
        unawaited(_loadHub());
      }
      return events;
    }
    final events = await _repository.listEvents();
    unawaited(_loadSummaries());
    unawaited(_loadHub());
    return events;
  }

  Future<void> _loadSummaries() async {
    try {
      final s = await _repository.paymentSummaries();
      if (mounted) setState(() => _summaries = s);
    } catch (_) {
      // Just no badges.
    }
  }

  Future<void> _loadHub() async {
    try {
      final s =
          await (widget.hubLoader ?? const EventHubRepository().summaries)();
      if (mounted) setState(() => _hub = s);
    } catch (_) {
      // Just no badges.
    } finally {
      if (mounted) setState(() => _hubLoaded = true);
    }
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _add() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const EventFormScreen()),
    );
    if (added == true) await _reload();
  }

  Future<void> _edit(Event event) async {
    final edited = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => EventFormScreen(event: event)),
    );
    if (edited == true) await _reload();
  }

  Future<void> _delete(Event event) async {
    final confirmed = await Ui.confirm(
      context,
      title: AppStrings.deleteEvent(event.kind.theLabel),
      message: AppStrings.confirmDeleteEvent(event.kind.theLabel),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await Ui.runGuarded(context, () => _repository.deleteEvent(event.id));
    if (mounted) await _reload();
  }

  Future<void> _open(Event event) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EventDetailScreen(event: event),
      ),
    );
    await _reload();
  }

  EventsView get _view => EventsView.values[_tabs.index];

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final isAdmin = session.isAdmin;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.events),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: pillTabs(
            controller: _tabs,
            onDark: true,
            tabs: const [
              Tab(text: AppStrings.eventsUpcoming),
              Tab(text: AppStrings.eventsPast),
              Tab(text: AppStrings.eventsMine),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            HideOnScroll.listener(
              visible: _fabShown,
              child: AsyncSection<List<Event>>(
                key: _sectionKey,
                load: _load,
                builder: (context, events, reload) =>
                    _list(events, isAdmin: isAdmin),
              ),
            ),
            if (session.canCreateEvents)
              PositionedDirectional(
                bottom: 20,
                end: 16,
                child: HideOnScroll(
                  visible: _fabShown,
                  // A small pill, not a slab over the list.
                  child: FloatingActionButton.extended(
                    heroTag: 'add-event',
                    onPressed: _add,
                    elevation: 3,
                    highlightElevation: 6,
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    extendedPadding:
                        const EdgeInsetsDirectional.fromSTEB(10, 0, 18, 0),
                    icon: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: AppColors.gold,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add_rounded,
                          size: 18, color: AppColors.navyDark),
                    ),
                    label: const Text(
                      AppStrings.eventNew,
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Event> events, {required bool isAdmin}) {
    final view = _view;
    final shown =
        eventsFor(view, events, hub: _hub, query: _query, today: widget.today);
    final hero =
        view == EventsView.upcoming && _query.isEmpty && shown.isNotEmpty
            ? shown.first
            : null;
    final rest = hero == null ? shown : shown.skip(1).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
      children: [
        if (events.length > 4)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: AppStrings.eventsSearchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: AppStrings.clearSelection,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
        if (shown.isEmpty) _empty(view),
        if (hero != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: EventHeroCard(
              event: hero,
              summary: _summaries[hero.id],
              hub: _hub[hero.id],
              today: widget.today,
              onTap: () => _open(hero),
              trailing: _menuFor(hero, isAdmin: isAdmin, onDark: true),
            ),
          ),
        for (var i = 0; i < rest.length; i++)
          Padding(
            key: ValueKey('${view.name}-${rest[i].id}'),
            padding: const EdgeInsets.only(bottom: 10),
            child: EventRow(
              event: rest[i],
              summary: _summaries[rest[i].id],
              hub: _hub[rest[i].id],
              today: widget.today,
              past: view == EventsView.past,
              onTap: () => _open(rest[i]),
              trailing: _menuFor(rest[i], isAdmin: isAdmin),
            ),
          ),
      ],
    );
  }

  Widget _empty(EventsView view) {
    if (view == EventsView.mine && !_hubLoaded) {
      return const Padding(
        key: ValueKey('mine-loading'),
        padding: EdgeInsets.only(top: 60),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_query.isNotEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 40),
        child: EmptyState(
          illustration: IllustrationKind.search,
          title: AppStrings.eventsNoMatch,
          body: AppStrings.nobodyHereBody,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: switch (view) {
        EventsView.upcoming => const EmptyState(
            illustration: IllustrationKind.events,
            title: AppStrings.eventsNoneUpcoming,
            body: AppStrings.eventsNoneUpcomingBody,
          ),
        EventsView.past => const EmptyState(
            illustration: IllustrationKind.events,
            title: AppStrings.eventsNonePast,
          ),
        EventsView.mine => const EmptyState(
            illustration: IllustrationKind.activities,
            title: AppStrings.eventsNoneMine,
            body: AppStrings.eventsNoneMineBody,
          ),
      },
    );
  }

  /// The admin edits and deletes; the activity's leader only edits it.
  Widget? _menuFor(Event event, {required bool isAdmin, bool onDark = false}) {
    if (!isAdmin && !(_hub[event.id]?.iLead ?? false)) return null;
    return _menu(event, canDelete: isAdmin, onDark: onDark);
  }

  Widget _menu(Event event, {required bool canDelete, bool onDark = false}) =>
      PopupMenuButton<_Action>(
        key: ValueKey('event-menu-${event.id}'),
        tooltip: AppStrings.editEvent(event.kind.theLabel),
        iconColor: onDark ? Colors.white : null,
        onSelected: (action) {
          if (action == _Action.edit) _edit(event);
          if (action == _Action.delete) _delete(event);
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: _Action.edit,
            child: ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(AppStrings.editEvent(event.kind.theLabel)),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          if (canDelete)
            PopupMenuItem(
              value: _Action.delete,
              child: ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: AppColors.danger),
                title: Text(
                  AppStrings.deleteEvent(event.kind.theLabel),
                  style: const TextStyle(color: AppColors.danger),
                ),
                contentPadding: EdgeInsets.zero,
              ),
            ),
        ],
      );
}

enum _Action { edit, delete }
