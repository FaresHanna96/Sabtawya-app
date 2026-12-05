import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../data/models/event.dart';
import '../../data/repositories/event_repository.dart';
import '../announcements/answer_tile.dart';

/// «جاي معانا؟» on an event, in three parts that read on their own:
/// my answer (big buttons, no numbers on them), «الردود» (how many chose
/// what, who is coming, and «عرض الكل»), and asking those who have not
/// answered, with when I last asked. A خادم asks their class
/// («اسأل خدام فصلي»); أمين الخدمة and a خادم عام ask everyone. [embedded] it
/// is the lower part of the payments summary card, else a card of its own.
class EventRsvpCard extends StatefulWidget {
  const EventRsvpCard({
    super.key,
    required this.load,
    required this.answer,
    this.everyone,
    this.ask,
    this.asksClass = false,
    this.embedded = false,
  });

  factory EventRsvpCard.of(
    String eventId, {
    Key? key,
    required bool seesEveryone,
    required bool asksClass,
    bool embedded = false,
  }) {
    const repository = EventRepository();
    return EventRsvpCard(
      key: key,
      embedded: embedded,
      load: () => repository.rsvp(eventId),
      answer: (choice) => repository.setRsvp(eventId, choice),
      everyone: seesEveryone ? () => repository.rsvpList(eventId) : null,
      ask: () => repository.askRsvp(eventId),
      asksClass: asksClass,
    );
  }

  final Future<EventRsvp?> Function() load;
  final Future<EventRsvp> Function(int choice) answer;

  /// Every servant's answer: أمين الخدمة, a خادم عام and a خادم with an
  /// events switch.
  final Future<List<RsvpPerson>> Function()? everyone;

  /// Asks those who have not answered; returns how many were asked.
  final Future<int> Function()? ask;

  /// The ask reaches my class only (a خادم): offered only when I have one.
  final bool asksClass;
  final bool embedded;

  @override
  State<EventRsvpCard> createState() => _EventRsvpCardState();
}

class _EventRsvpCardState extends State<EventRsvpCard> {
  EventRsvp? _rsvp;
  List<RsvpPerson>? _everyone;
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
    await _loadEveryone();
  }

  Future<void> _loadEveryone() async {
    final everyone = widget.everyone;
    if (everyone == null) return;
    try {
      final people = await everyone();
      if (mounted) setState(() => _everyone = people);
    } catch (_) {
      // The class list (or the counts) still show.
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
    await _loadEveryone();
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
    if (!ok) return;
    Ui.success(context, AppStrings.rsvpAsked(count));
    // Shows «سألت دلوقتي».
    try {
      final rsvp = await widget.load();
      if (mounted && rsvp != null) setState(() => _rsvp = rsvp);
    } catch (_) {}
  }

  /// Whose answers this card counts: everyone, or my class and me.
  List<RsvpPerson> _scope(EventRsvp rsvp) =>
      _everyone ??
      (rsvp.classmates.isEmpty
          ? const <RsvpPerson>[]
          : [
              RsvpPerson(fullName: AppStrings.rsvpMe, choice: rsvp.mine),
              ...rsvp.classmates,
            ]);

  Future<void> _showAll(List<RsvpPerson> people) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (_) => RsvpPeopleSheet(
        people: people,
        title: _everyone == null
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
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: section,
      ),
    );
  }

  Widget _section(EventRsvp rsvp) {
    final scope = _scope(rsvp);
    final counts = scope.isEmpty
        ? rsvp.counts
        : [
            for (var i = 0; i < AppStrings.rsvpChoices.length; i++)
              scope.where((p) => p.choice == i).length,
          ];
    final waiting =
        scope.isEmpty ? null : scope.where((p) => p.choice == null).length;
    final anyAnswer = counts.any((c) => c > 0);
    // Those the ask reaches who have not answered (never me).
    final toAsk = widget.asksClass
        ? rsvp.classmates.where((p) => p.choice == null).length
        : (_everyone ?? const <RsvpPerson>[])
            .where((p) => p.choice == null)
            .length;
    final canAsk = widget.ask != null &&
        !rsvp.closed &&
        (!widget.asksClass || rsvp.classmates.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(rsvp: rsvp),
        if (!rsvp.closed) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < AppStrings.rsvpChoices.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _AnswerButton(
                    index: i,
                    chosen: rsvp.mine == i,
                    onTap: _busy ? null : () => _answer(i),
                  ),
                ),
              ],
            ],
          ),
        ],
        if (anyAnswer || scope.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Results(
            counts: counts,
            waiting: waiting,
            coming: [
              for (final p in scope)
                if (p.choice == 0) p.fullName,
            ],
            scopeLabel: scope.isEmpty
                ? null
                : _everyone == null
                    ? AppStrings.rsvpMyClass
                    : AppStrings.rsvpAllServants,
            onShowAll: scope.isEmpty ? null : () => _showAll(scope),
          ),
        ],
        if (canAsk) ...[
          const SizedBox(height: 12),
          _AskPart(
            askedAt: rsvp.askedAt,
            waiting: toAsk,
            label: widget.asksClass
                ? AppStrings.rsvpAskClass
                : AppStrings.rsvpAsk,
            busy: _busy,
            onAsk: _ask,
          ),
        ],
      ],
    );
  }
}

/// The question and where I stand: «اختار ردك بضغطة», «ردك: «جاي»» or that
/// the day has passed.
class _Header extends StatelessWidget {
  const _Header({required this.rsvp});

  final EventRsvp rsvp;

  @override
  Widget build(BuildContext context) {
    final mine = rsvp.mine;
    final note = rsvp.closed
        ? AppStrings.rsvpClosedNote
        : mine == null
            ? AppStrings.rsvpPickAnswer
            : AppStrings.rsvpYourAnswer(AppStrings.rsvpChoices[mine]);
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.gold.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.celebration_rounded,
              color: AppColors.gold, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rsvp.closed ? AppStrings.rsvpClosedTitle : AppStrings.rsvpTitle,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Text(
                note,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: mine == null ? FontWeight.w500 : FontWeight.w700,
                  color: mine == null || rsvp.closed
                      ? AppColors.muted
                      : AppColors.readable(rsvpLook(mine).$2),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One answer to tap: its icon and words, filled and ticked when chosen.
class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.index,
    required this.chosen,
    required this.onTap,
  });

  final int index;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = rsvpLook(index);
    final radius = BorderRadius.circular(14);
    final ink = chosen ? Colors.white : AppColors.readable(color);
    return Semantics(
      button: true,
      selected: chosen,
      child: Material(
        color: chosen ? color : color.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: color.withValues(alpha: chosen ? 1 : 0.4),
            width: chosen ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(chosen ? Icons.check_circle_rounded : icon,
                      color: ink, size: 22),
                  const SizedBox(height: 2),
                  Text(
                    AppStrings.rsvpChoices[index],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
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

/// «الردود»: a pill per answer with its count (and those who have not
/// answered), who is coming as chips, and «عرض الكل».
class _Results extends StatelessWidget {
  const _Results({
    required this.counts,
    required this.waiting,
    required this.coming,
    required this.scopeLabel,
    required this.onShowAll,
  });

  static const _shown = 8;

  final List<int> counts;
  final int? waiting;
  final List<String> coming;
  final String? scopeLabel;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) {
    Widget pill(IconData icon, Color color, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.readable(color),
                  ),
                ),
              ),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  scopeLabel == null
                      ? AppStrings.rsvpResults
                      : '${AppStrings.rsvpResults} • $scopeLabel',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
              ),
              if (onShowAll != null)
                TextButton.icon(
                  onPressed: onShowAll,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.groups_rounded, size: 18),
                  label: const Text(AppStrings.rsvpShowAll),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < counts.length; i++)
                pill(rsvpLook(i).$1, rsvpLook(i).$2,
                    AppStrings.rsvpStat(AppStrings.rsvpChoices[i], counts[i])),
              if (waiting != null && waiting! > 0)
                pill(Icons.schedule_rounded, AppColors.muted,
                    AppStrings.rsvpStat(AppStrings.rsvpNoAnswer, waiting!)),
            ],
          ),
          if (coming.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '${AppStrings.rsvpComing} (${coming.length})',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final n in coming.take(_shown))
                  PersonChip(name: n, color: rsvpLook(0).$2),
                if (coming.length > _shown)
                  Text(
                    AppStrings.andOthers(coming.length - _shown),
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.muted),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Asking those who have not answered. Before: the button and who it
/// reaches. After: when I asked and how many are still waiting, with
/// «فكّرهم تاني» while some are.
class _AskPart extends StatelessWidget {
  const _AskPart({
    required this.askedAt,
    required this.waiting,
    required this.label,
    required this.busy,
    required this.onAsk,
  });

  final DateTime? askedAt;
  final int waiting;
  final String label;
  final bool busy;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final asked = askedAt;
    final button = OutlinedButton.icon(
      onPressed: busy ? null : onAsk,
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.card,
        minimumSize: const Size.fromHeight(44),
        shape: const StadiumBorder(),
      ),
      icon: const Icon(Icons.notifications_active_outlined, size: 20),
      label: Text(asked == null ? label : AppStrings.rsvpAskAgain),
    );
    if (asked == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          button,
          const SizedBox(height: 4),
          const Text(
            AppStrings.rsvpAskHint,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                waiting == 0
                    ? Icons.done_all_rounded
                    : Icons.mark_email_read_rounded,
                size: 20,
                color: waiting == 0 ? AppColors.success : AppColors.navy,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppStrings.rsvpAskedNote(
                      AppDateUtils.sinceLabel(asked), waiting),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (waiting > 0) ...[
            const SizedBox(height: 8),
            button,
          ],
        ],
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
