import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../data/repositories/event_repository.dart';
import 'event_detail_screen.dart';

/// «عليك في «الرحلة»»: a servant's open jobs and preps, one line per activity
/// that has any; nothing when there are none.
class EventDutiesCard extends StatelessWidget {
  const EventDutiesCard({
    super.key,
    required this.events,
    required this.summaries,
    required this.onOpen,
  });

  final List<Event> events;
  final Map<String, EventHubSummary> summaries;
  final void Function(Event) onOpen;

  @override
  Widget build(BuildContext context) {
    final mine = [
      for (final e in events)
        if (summaries[e.id]?.needsMe ?? false) e,
    ];
    if (mine.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SectionCard(
        icon: Icons.hub_rounded,
        accent: AppColors.gold,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in mine)
              InkWell(
                onTap: () => onOpen(e),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(AppStrings.eventDutiesTitle(e.title),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The card on the servant's home: reads the coming activities and what is
/// open for the signed-in servant. Quiet while loading and on any failure.
class LiveEventDuties extends StatefulWidget {
  const LiveEventDuties({super.key, this.reloadToken = 0});

  final int reloadToken;

  @override
  State<LiveEventDuties> createState() => _LiveEventDutiesState();
}

class _LiveEventDutiesState extends State<LiveEventDuties> {
  List<Event> _events = const [];
  Map<String, EventHubSummary> _summaries = const {};

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(LiveEventDuties old) {
    super.didUpdateWidget(old);
    if (old.reloadToken != widget.reloadToken) _read();
  }

  Future<void> _read() async {
    try {
      final summaries = await const EventHubRepository().summaries();
      final events = await const EventRepository().upcomingEvents();
      if (mounted) {
        setState(() {
          _summaries = summaries;
          _events = events;
        });
      }
    } catch (_) {
      // The home simply shows nothing here.
    }
  }

  @override
  Widget build(BuildContext context) => EventDutiesCard(
        events: _events,
        summaries: _summaries,
        onOpen: (e) => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => EventDetailScreen(event: e)),
        ),
      );
}
