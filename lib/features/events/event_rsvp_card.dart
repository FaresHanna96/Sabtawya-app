import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/online_action.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/rsvp_look.dart';
import '../../data/models/event.dart';
import '../../data/repositories/event_repository.dart';
import '../announcements/answer_tile.dart';

/// «جاي معانا؟» on an event, kept small: one line with the question and my
/// answer, one row of slim buttons, one line of counts with «مين جاي؟» (the
/// names are in its sheet), and one line to ask those who have not answered.
/// A خادم asks their class («اسأل خدام فصلي»); أمين الخدمة and a خادم عام
/// ask everyone. [embedded] it is the lower part of the payments summary
/// card, else a card of its own.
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

  @override
  void didUpdateWidget(covariant EventRsvpCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Learnt late that I lead this activity: now I see everyone's answer.
    if (oldWidget.everyone == null && widget.everyone != null) _loadEveryone();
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

  Future<void> _answer(int choice) async {
    if (_busy || _rsvp?.mine == choice) return;
    setState(() => _busy = true);
    EventRsvp? next;
    await runOnline(
      context,
      () async {
        next = await widget.answer(choice);
      },
      offlineMessage: AppStrings.pollNeedsConnection,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _rsvp = next ?? _rsvp;
    });
    await _loadEveryone();
  }

  Future<void> _ask() async {
    if (_busy) return;
    setState(() => _busy = true);
    var count = 0;
    final ok = await runOnline(
      context,
      () async {
        count = await widget.ask!();
      },
      offlineMessage: AppStrings.pollNeedsConnection,
    );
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
    // Grows and shrinks smoothly when a line comes or goes.
    final section = AnimatedSize(
      duration: _motion(context, 300),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _section(rsvp),
    );
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const Divider(height: 12), _Appear(child: section)],
      );
    }
    return _Appear(
      rise: 14,
      child: Card(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.goldTint.withValues(alpha: rsvp.closed ? 0 : 0.7),
                Colors.white,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: section,
          ),
        ),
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
        scope.isEmpty ? 0 : scope.where((p) => p.choice == null).length;
    // Those the ask reaches who have not answered (never me).
    final toAsk = widget.asksClass
        ? rsvp.classmates.where((p) => p.choice == null).length
        : (_everyone ?? const <RsvpPerson>[])
            .where((p) => p.choice == null)
            .length;
    final canAsk = widget.ask != null &&
        !rsvp.closed &&
        (!widget.asksClass || rsvp.classmates.isNotEmpty);
    final showCounts = counts.any((c) => c > 0) || scope.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(rsvp: rsvp),
        if (!rsvp.closed) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < AppStrings.rsvpChoices.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _Appear(
                    delay: 70 * (i + 1),
                    child: _AnswerButton(
                      index: i,
                      chosen: rsvp.mine == i,
                      onTap: _busy ? null : () => _answer(i),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        if (showCounts) ...[
          const SizedBox(height: 8),
          _CountsLine(
            counts: counts,
            waiting: waiting,
            onShowAll: scope.isEmpty ? null : () => _showAll(scope),
          ),
        ],
        if (canAsk)
          _AskLine(
            askedAt: rsvp.askedAt,
            waiting: toAsk,
            label:
                widget.asksClass ? AppStrings.rsvpAskClass : AppStrings.rsvpAsk,
            busy: _busy,
            onAsk: _ask,
          ),
      ],
    );
  }
}

/// How long a motion takes, or none when the phone asks for less motion.
Duration _motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: ms);

/// Slides and fades its child in once, when it first shows.
class _Appear extends StatelessWidget {
  const _Appear({required this.child, this.delay = 0, this.rise = 10});

  final Widget child;
  final int delay;
  final double rise;

  @override
  Widget build(BuildContext context) {
    final duration = _motion(context, 420 + delay);
    if (duration == Duration.zero) return child;
    final start = delay / (420 + delay);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
            offset: Offset(0, rise * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}

/// «جاي معانا؟» with a waving badge and, on the same line, my answer (it
/// slides in when it changes) or that the day has passed.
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
    final noteColor = mine == null || rsvp.closed
        ? AppColors.muted
        : AppColors.readable(rsvpLook(mine).$2);
    return Row(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: _motion(context, 900),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: rsvp.closed
                    ? const [AppColors.muted, AppColors.navyLight]
                    : const [AppColors.gold, AppColors.coral],
              ),
              boxShadow: [
                BoxShadow(
                  color: (rsvp.closed ? AppColors.muted : AppColors.coral)
                      .withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              rsvp.closed
                  ? Icons.event_busy_rounded
                  : Icons.emoji_people_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                rsvp.closed ? AppStrings.rsvpClosedTitle : AppStrings.rsvpTitle,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              if (!rsvp.closed) const _ServantsTag(),
              AnimatedSwitcher(
                duration: _motion(context, 320),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.5),
                      end: Offset.zero,
                    ).animate(
                        CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                    child: child,
                  ),
                ),
                child: Text(
                  note,
                  key: ValueKey(note),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        mine == null ? FontWeight.w500 : FontWeight.w700,
                    color: noteColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// «للخدام»: this asks the servants, not the children.
class _ServantsTag extends StatelessWidget {
  const _ServantsTag();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: const ShapeDecoration(
          color: AppColors.navyTint,
          shape: StadiumBorder(),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.badge_rounded, size: 13, color: AppColors.navy),
            SizedBox(width: 3),
            Text(
              AppStrings.rsvpForServants,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ],
        ),
      );
}

/// One answer to tap, slim: its icon beside its words. It sinks a little
/// under the finger, and when chosen it fills with its colour, glows and
/// pops, and its icon turns into a tick.
class _AnswerButton extends StatefulWidget {
  const _AnswerButton({
    required this.index,
    required this.chosen,
    required this.onTap,
  });

  final int index;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  State<_AnswerButton> createState() => _AnswerButtonState();
}

class _AnswerButtonState extends State<_AnswerButton> {
  bool _pressed = false;

  void _press(bool down) {
    if (_pressed != down && mounted) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color) = rsvpLook(widget.index);
    final chosen = widget.chosen;
    final radius = BorderRadius.circular(14);
    final ink = chosen ? Colors.white : AppColors.readable(color);
    final fast = _motion(context, 160);
    final soft = _motion(context, 300);
    return Semantics(
      button: true,
      selected: chosen,
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1,
        duration: fast,
        curve: Curves.easeOut,
        child: TweenAnimationBuilder<double>(
          // A small pop each time it becomes the answer.
          key: ValueKey(chosen),
          tween: Tween(begin: chosen ? 0.9 : 1, end: 1),
          duration: _motion(context, 520),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: AnimatedContainer(
            duration: soft,
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 40),
            decoration: BoxDecoration(
              borderRadius: radius,
              color: chosen ? null : color.withValues(alpha: 0.07),
              gradient: chosen
                  ? LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [
                        Color.lerp(color, Colors.white, 0.12)!,
                        color,
                      ],
                    )
                  : null,
              border: Border.all(
                color: color.withValues(alpha: chosen ? 0 : 0.35),
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: chosen ? 0.38 : 0),
                  blurRadius: chosen ? 12 : 0,
                  offset: Offset(0, chosen ? 4 : 0),
                ),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onTap,
                onTapDown: widget.onTap == null ? null : (_) => _press(true),
                onTapUp: (_) => _press(false),
                onTapCancel: () => _press(false),
                borderRadius: radius,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedSwitcher(
                            duration: soft,
                            transitionBuilder: (child, a) => ScaleTransition(
                              scale: CurvedAnimation(
                                  parent: a, curve: Curves.easeOutBack),
                              child: child,
                            ),
                            child: Icon(
                              chosen ? Icons.check_circle_rounded : icon,
                              key: ValueKey(chosen),
                              color: ink,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 4),
                          AnimatedDefaultTextStyle(
                            duration: soft,
                            style: TextStyle(
                              fontFamily:
                                  DefaultTextStyle.of(context).style.fontFamily,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                            child: Text(AppStrings.rsvpChoices[widget.index]),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One slim bar split by the answers' colours (grey for no answer yet): it
/// fills in when it shows and slides when an answer changes.
class _ResultsBar extends StatelessWidget {
  const _ResultsBar({required this.counts, required this.waiting});

  final List<int> counts;
  final int waiting;

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (var i = 0; i < counts.length; i++) (counts[i], rsvpLook(i).$2),
      (waiting, AppColors.muted.withValues(alpha: 0.25)),
    ];
    final total = parts.fold<int>(0, (sum, p) => sum + p.$1);
    if (total == 0) return const SizedBox.shrink();
    final duration = _motion(context, 700);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final shown = [
            for (var k = 0; k < parts.length; k++)
              if (parts[k].$1 > 0) k,
          ];
          final room = box.maxWidth - 2 * (shown.length - 1) - 0.5;
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: duration,
            curve: Curves.easeOutCubic,
            builder: (_, grow, __) => ClipRect(
              child: Row(
                children: [
                  for (var k = 0; k < parts.length; k++)
                    AnimatedContainer(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      width: parts[k].$1 == 0
                          ? 0
                          : room * parts[k].$1 / total * grow,
                      height: 7,
                      margin: EdgeInsetsDirectional.only(
                        end: parts[k].$1 == 0 || k == shown.last ? 0 : 2,
                      ),
                      decoration: BoxDecoration(
                        color: parts[k].$2,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A number that rolls up when it changes.
class _RollingCount extends StatelessWidget {
  const _RollingCount({required this.n, required this.style});

  final int n;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: _motion(context, 360),
        transitionBuilder: (child, a) => ClipRect(
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.8), end: Offset.zero)
                .animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
            child: FadeTransition(opacity: a, child: child),
          ),
        ),
        child: Text('$n', key: ValueKey(n), style: style),
      );
}

/// The results bar, then how many chose each answer (same icons and
/// colours as the buttons) and how many have not answered, with «مين جاي؟»
/// for the names.
class _CountsLine extends StatelessWidget {
  const _CountsLine({
    required this.counts,
    required this.waiting,
    required this.onShowAll,
  });

  final List<int> counts;
  final int waiting;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) {
    Widget stat(IconData icon, Color color, int n, String label) => Semantics(
          label: AppStrings.rsvpStat(label, n),
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 3),
              _RollingCount(
                n: n,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.readable(color),
                ),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResultsBar(counts: counts, waiting: waiting),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (var i = 0; i < counts.length; i++)
                    stat(rsvpLook(i).$1, rsvpLook(i).$2, counts[i],
                        AppStrings.rsvpChoices[i]),
                  if (waiting > 0)
                    stat(Icons.schedule_rounded, AppColors.muted, waiting,
                        AppStrings.rsvpNoAnswer),
                ],
              ),
            ),
            if (onShowAll != null)
              TextButton.icon(
                onPressed: onShowAll,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  backgroundColor: AppColors.navyTint,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.groups_rounded, size: 18),
                label: const Text(AppStrings.rsvpWho),
              ),
          ],
        ),
      ],
    );
  }
}

/// A bell that rings once when it shows.
class _RingingBell extends StatelessWidget {
  const _RingingBell();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: _motion(context, 1100),
        builder: (_, v, child) => Transform.rotate(
          // A swing that fades out: about three back-and-forths.
          angle: math.sin(v * math.pi * 6) * 0.35 * (1 - v),
          alignment: Alignment.topCenter,
          child: child,
        ),
        child: const Icon(Icons.notifications_active_rounded, size: 18),
      );
}

/// One line to ask: the button, or after asking when I asked and how many
/// are still waiting, with «فكّرهم» while some are. It cross-fades between
/// the two.
class _AskLine extends StatelessWidget {
  const _AskLine({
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
    final button = TextButton.icon(
      onPressed: busy ? null : onAsk,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
      icon: const _RingingBell(),
      label: Text(
        asked == null ? label : AppStrings.rsvpAskAgain,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final Widget line = asked == null
        ? Row(
            key: const ValueKey('ask'),
            children: [Flexible(child: button)],
          )
        // A wrap, not a row: when the note and the button do not fit side
        // by side the button moves under the note instead of being cut.
        : Wrap(
            key: ValueKey('asked$waiting'),
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 2,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    waiting == 0
                        ? Icons.done_all_rounded
                        : Icons.mark_email_read_rounded,
                    size: 16,
                    color: waiting == 0 ? AppColors.success : AppColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      AppStrings.rsvpAskedNote(
                          AppDateUtils.sinceLabel(asked), waiting),
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
              if (waiting > 0) button,
            ],
          );
    return AnimatedSwitcher(
      duration: _motion(context, 350),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SizeTransition(sizeFactor: a, child: child),
      ),
      child: line,
    );
  }
}

/// Servants grouped by their answer, those who have not answered last, and
/// within each answer by class (when they come from more than one).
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
    final sorted = byClass(people);
    // One class (or none known): no class names, they'd say the same.
    final labelled = {for (final p in people) p.className}.length > 1;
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
                  choice == null ? Icons.schedule_rounded : rsvpLook(choice).$1,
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
            if (!labelled)
              PeopleChips(
                names: [
                  for (final p in sorted)
                    if (p.choice == choice) p.fullName,
                ],
                color: choice == null ? AppColors.muted : rsvpLook(choice).$2,
              )
            else
              for (final cls in {
                for (final p in sorted)
                  if (p.choice == choice) p.className,
              }) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Text(
                    cls ?? AppStrings.rsvpNoClass,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted),
                  ),
                ),
                PeopleChips(
                  names: [
                    for (final p in sorted)
                      if (p.choice == choice && p.className == cls) p.fullName,
                  ],
                  color: choice == null ? AppColors.muted : rsvpLook(choice).$2,
                ),
              ],
          ],
      ],
    );
  }
}
