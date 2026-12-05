import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/models/event.dart';
import '../../data/repositories/event_repository.dart';
import '../announcements/answer_tile.dart';

/// «جاي معانا؟» on an event: my answer with one tap, the counts, and
/// «مين جاي؟» (my class's servants; whoever may ask sees everyone). [embedded]
/// it is the lower part of the payments summary card, else a card of its own.
class EventRsvpCard extends StatefulWidget {
  const EventRsvpCard({
    super.key,
    required this.load,
    required this.answer,
    this.everyone,
    this.ask,
    this.embedded = false,
  });

  factory EventRsvpCard.of(
    String eventId, {
    Key? key,
    required bool canAsk,
    bool embedded = false,
  }) {
    const repository = EventRepository();
    return EventRsvpCard(
      key: key,
      embedded: embedded,
      load: () => repository.rsvp(eventId),
      answer: (choice) => repository.setRsvp(eventId, choice),
      everyone: canAsk ? () => repository.rsvpList(eventId) : null,
      ask: canAsk ? () => repository.askRsvp(eventId) : null,
    );
  }

  final Future<EventRsvp?> Function() load;
  final Future<EventRsvp> Function(int choice) answer;

  /// Both given for أمين الخدمة, a خادم عام and a خادم with an events switch.
  final Future<List<RsvpPerson>> Function()? everyone;
  final Future<int> Function()? ask;
  final bool embedded;

  @override
  State<EventRsvpCard> createState() => _EventRsvpCardState();
}

class _EventRsvpCardState extends State<EventRsvpCard> {
  EventRsvp? _rsvp;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rsvp = await widget.load();
      if (mounted) setState(() => _rsvp = rsvp);
    } catch (_) {
      // An extra on top of the payments list: never block it.
    }
  }

  bool _online() {
    if (ConnectivityService.instance.isOnline) return true;
    Ui.info(context, AppStrings.pollNeedsConnection);
    return false;
  }

  Future<void> _answer(int choice) async {
    if (_busy || _rsvp?.mine == choice || !_online()) return;
    setState(() => _busy = true);
    EventRsvp? next;
    await Ui.runGuarded(context, () async {
      next = await widget.answer(choice);
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _rsvp = next ?? _rsvp;
    });
  }

  Future<void> _ask() async {
    if (_busy || !_online()) return;
    setState(() => _busy = true);
    var count = 0;
    final ok = await Ui.runGuarded(context, () async {
      count = await widget.ask!();
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Ui.success(context, AppStrings.rsvpAsked(count));
  }

  Future<void> _showWho() async {
    var people = _rsvp!.classmates;
    final everyone = widget.everyone;
    if (everyone != null) {
      final ok = await Ui.runGuarded(context, () async {
        people = await everyone();
      });
      if (!ok || !mounted) return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (_) => RsvpPeopleSheet(
        people: people,
        title: everyone == null
            ? AppStrings.rsvpMyClass
            : AppStrings.rsvpAllServants,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rsvp = _rsvp;
    if (rsvp == null) return const SizedBox.shrink();
    final section = _section(rsvp);
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const Divider(height: 12), section],
      );
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: section,
      ),
    );
  }

  Widget _section(EventRsvp rsvp) {
    final canSeeWho = widget.everyone != null || rsvp.classmates.isNotEmpty;
    // A finished day that nobody answered has no numbers worth showing.
    final showChoices = !rsvp.closed || rsvp.counts.any((c) => c > 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // «مين جاي؟» drops under the title when both do not fit.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rsvp.closed
                      ? AppStrings.rsvpClosedTitle
                      : AppStrings.rsvpTitle,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                if (!rsvp.closed)
                  Text(
                    rsvp.mine == null
                        ? AppStrings.pollTapToAnswer
                        : AppStrings.pollAnswered,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
              ],
            ),
            if (canSeeWho)
              TextButton.icon(
                onPressed: _showWho,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.groups_rounded, size: 18),
                label: const Text(AppStrings.rsvpWho),
              ),
          ],
        ),
        if (showChoices) ...[
          const SizedBox(height: 4),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < AppStrings.rsvpChoices.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _RsvpButton(
                      index: i,
                      count: rsvp.counts[i],
                      chosen: rsvp.mine == i,
                      onTap: rsvp.closed || _busy ? null : () => _answer(i),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (widget.ask != null && !rsvp.closed) ...[
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _busy ? null : _ask,
            style: OutlinedButton.styleFrom(
              backgroundColor: AppColors.card,
              minimumSize: const Size.fromHeight(36),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.notifications_active_outlined, size: 18),
            label: const Text(AppStrings.rsvpAsk),
          ),
        ],
      ],
    );
  }
}

class _RsvpButton extends StatelessWidget {
  const _RsvpButton({
    required this.index,
    required this.count,
    required this.chosen,
    required this.onTap,
  });

  final int index;
  final int count;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = rsvpLook(index);
    final radius = BorderRadius.circular(12);
    final ink = chosen ? Colors.white : color;
    return Semantics(
      button: true,
      selected: chosen,
      child: Material(
        color: chosen ? color : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: color.withValues(alpha: chosen ? 1 : 0.35)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Icon(
                        chosen ? Icons.check_rounded : icon,
                        color: ink,
                        size: 16,
                      ),
                      Text(
                        '$count',
                        style: TextStyle(
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    AppStrings.rsvpChoices[index],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Servants grouped by their answer, those who have not answered last.
class RsvpPeopleSheet extends StatelessWidget {
  const RsvpPeopleSheet({super.key, required this.people, required this.title});

  final List<RsvpPerson> people;
  final String title;

  @override
  Widget build(BuildContext context) {
    final groups = <(String, int?)>[
      for (var i = 0; i < AppStrings.rsvpChoices.length; i++)
        (AppStrings.rsvpChoices[i], i),
      (AppStrings.rsvpNoAnswer, null),
    ];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        for (final (label, choice) in groups)
          if (people.any((p) => p.choice == choice)) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  choice == null
                      ? Icons.schedule_rounded
                      : rsvpLook(choice).$1,
                  size: 20,
                  color: choice == null ? AppColors.muted : rsvpLook(choice).$2,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$label (${people.where((p) => p.choice == choice).length})',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            PeopleChips(
              names: [
                for (final p in people)
                  if (p.choice == choice) p.fullName,
              ],
              color: choice == null ? AppColors.muted : rsvpLook(choice).$2,
            ),
          ],
      ],
    );
  }
}
