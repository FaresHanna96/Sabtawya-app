import 'package:flutter/material.dart';
import '../../core/utils/phone.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/calendar_grid.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/child.dart';
import '../../data/models/event.dart';
import '../../data/models/profile.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/event_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../state/session_controller.dart';
import '../children/birthday_whatsapp_button.dart';
import '../children/child_profile_screen.dart';
import '../events/event_cards.dart';
import '../events/event_detail_screen.dart';
import '../events/event_look.dart';

enum _Kind { child, servant, event }

/// One thing on a day: a birthday or an event.
class _Item {
  const _Item({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.date,
    this.onTap,
    this.action,
    this.event,
    this.summary,
  });

  final _Kind kind;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  /// A birthday's WhatsApp greeting button (shows nothing without a number).
  final Widget? action;

  /// The day it falls on, for the date cube.
  final DateTime date;

  /// An activity's own data, for its kind colour and money badge.
  final Event? event;
  final EventPaymentSummary? summary;
}

/// What the calendar shows: birthdays, activities and their money.
class CalendarData {
  const CalendarData({
    required this.children,
    required this.servants,
    required this.events,
    this.payments = const {},
  });

  final List<Child> children;
  final List<Profile> servants;
  final List<Event> events;

  /// Money per activity (event id -> summary); empty when it can't be read.
  final Map<String, EventPaymentSummary> payments;
}

/// A month calendar of birthdays (المخدومين and الخدام) and events (الفعاليات).
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, this.load, this.today});

  /// Tests feed the calendar without the database.
  final Future<CalendarData> Function()? load;

  /// Tests pin the day.
  final DateTime? today;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const _children = ChildRepository();
  static const _servants = ServantRepository();
  static const _events = EventRepository();

  DateTime get _now => widget.today ?? DateTime.now();
  late DateTime _month = DateTime(_now.year, _now.month);
  late DateTime _selected = CalendarGrid.dayOf(_now);
  final _shown = <_Kind>{..._Kind.values};

  // Three independent reads, side by side.
  Future<CalendarData> _load() async {
    if (widget.load != null) return widget.load!();
    final scope = context.read<SessionController>().homeClassScope;
    final (children, servants, events, payments) = await (
      _children.all(includeInactive: false),
      _servants.birthdays(),
      _events.listEvents(),
      // The money badge is extra: without it an activity shows its price.
      _events
          .paymentSummaries()
          .catchError((Object _) => <String, EventPaymentSummary>{}),
    ).wait;
    return CalendarData(
        children: [
          for (final c in children)
            if (scope?.contains(c.classId) ?? true) c,
        ],
        servants: servants,
        events: events,
        payments: payments);
  }

  /// +1 / -1: which way the month grid slides in (RTL: next comes from left).
  double _slideDir = -1;

  void _go(int months) => setState(() {
        HapticFeedback.selectionClick();
        _slideDir = months > 0 ? -1 : 1;
        _month = DateTime(_month.year, _month.month + months);
        // Keep the selection in the visible month.
        _selected = DateTime(_month.year, _month.month, 1);
      });

  void _today() => setState(() {
        final now = _now;
        _month = DateTime(now.year, now.month);
        _selected = CalendarGrid.dayOf(now);
      });

  /// The birthday's two ways to reach the person: the WhatsApp greeting and a
  /// call. Both go to the child's own number, else the mother's, else the
  /// father's; a servant has only their own.
  Widget _birthdayActions({
    required String name,
    required String me,
    required String? mobile,
    Child? child,
    bool girl = false,
  }) {
    // A child with no number of their own: the mother's, then the father's.
    final number = child != null
        ? (callNumberFor(child) ?? '')
        : (mobile ?? '').trim();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BirthdayWhatsAppButton(
          name: name,
          servantName: me,
          ownMobile: mobile,
          child: child,
          girl: girl,
        ),
        if (number.isNotEmpty)
          IconButton(
            tooltip: AppStrings.call,
            icon: const Icon(Icons.call_rounded, size: 20),
            color: AppColors.success,
            onPressed: () => callNumber(number),
          ),
      ],
    );
  }

  /// Everything that happens on [day], for the kinds currently shown.
  List<_Item> _itemsOn(
    DateTime day,
    CalendarData data,
    Map<String, String> classNames,
  ) {
    final items = <_Item>[];
    final me = context.read<SessionController>().displayName;

    if (_shown.contains(_Kind.child)) {
      final born = data.children.where((c) =>
          c.birthDate != null &&
          CalendarGrid.sameDay(
              CalendarGrid.birthdayIn(c.birthDate!, day.year), day));
      for (final c in born) {
        items.add(_Item(
          kind: _Kind.child,
          date: day,
          title: '${c.fullName} 🎂',
          subtitle: [
            if (classNames[c.classId] != null) classNames[c.classId]!,
            '${AppStrings.turningAge} ${day.year - c.birthDate!.year} '
                '${AppStrings.years}',
          ].join(' • '),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => ChildProfileScreen(childId: c.id),
            ),
          ),
          action: _birthdayActions(
            name: c.fullName,
            me: me,
            mobile: c.mobile,
            child: c,
            girl: c.gender == Gender.girl,
          ),
        ));
      }
    }

    if (_shown.contains(_Kind.servant)) {
      final born = data.servants.where((p) =>
          p.birthDate != null &&
          CalendarGrid.sameDay(
              CalendarGrid.birthdayIn(p.birthDate!, day.year), day));
      for (final p in born) {
        items.add(_Item(
          kind: _Kind.servant,
          date: day,
          title: '${p.fullName} 🎂',
          subtitle: [
            p.roleLabel,
            '${AppStrings.turningAge} ${day.year - p.birthDate!.year} '
                '${AppStrings.years}',
          ].join(' • '),
          action: _birthdayActions(
            name: p.fullName,
            me: me,
            mobile: p.mobile,
            girl: p.gender == Gender.girl,
          ),
        ));
      }
    }

    // A day's birthdays read A to Z; events follow them.
    items.sort((a, b) => ArabicSort.compare(a.title, b.title));

    if (_shown.contains(_Kind.event)) {
      for (final e in data.events) {
        if (CalendarGrid.sameDay(e.eventDate, day)) {
          items.add(_Item(
            kind: _Kind.event,
            date: day,
            title: e.title,
            subtitle: [
              e.kind.label,
              if ((e.place ?? '').isNotEmpty) e.place!,
            ].join(' • '),
            event: e,
            summary: data.payments[e.id],
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => EventDetailScreen(event: e),
              ),
            ),
          ));
        }
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final classNames = {
      for (final c in context.watch<SessionController>().visibleClasses)
        c.classId: c.className,
    };

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.calendarTitle)),
      body: SafeArea(
        child: AsyncSection<CalendarData>(
          load: _load,
          builder: (context, data, _) {
            final selectedItems = _itemsOn(_selected, data, classNames);

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _filters(),
                const SizedBox(height: 12),
                SectionCard(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                  // Swipe the grid to change month (RTL: right = next).
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragEnd: (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v > 250) _go(1);
                      if (v < -250) _go(-1);
                    },
                    child: Column(
                      children: [
                        _monthHeader(),
                        _monthSummary(data),
                        const SizedBox(height: 6),
                        _weekdayRow(),
                        // The month's days slide in from the side it came
                        // from when the arrows change the month.
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween(
                                begin: Offset(0.15 * _slideDir, 0),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Column(
                            key: ValueKey(_month),
                            children: [
                              for (final week in CalendarGrid.weeks(
                                _month.year,
                                _month.month,
                              ))
                                Row(
                                  children: [
                                    for (final day in week)
                                      Expanded(
                                        child: day == null
                                            ? const SizedBox(height: 46)
                                            : _dayCell(
                                                day,
                                                _itemsOn(day, data, classNames),
                                              ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _legend(),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Align(
                            key: ValueKey(_selected),
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              AppDateUtils.formatDayDate(_selected),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedScale(
                        scale: selectedItems.isEmpty ? 0 : 1,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutBack,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.navy.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${selectedItems.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, 0.04),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: selectedItems.isEmpty
                      ? Padding(
                          key: ValueKey('empty-$_selected'),
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: const Center(
                            child: Column(
                              children: [
                                Float(
                                  distance: 5,
                                  child: Icon(
                                    Icons.event_available_outlined,
                                    size: 40,
                                    color: AppColors.muted,
                                  ),
                                ),
                                SizedBox(height: 8),
                                Text(
                                  AppStrings.calendarNothing,
                                  style: TextStyle(color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Column(
                          key: ValueKey(_selected),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, item) in selectedItems.indexed)
                              staggered(i, _tile(item)),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _filters() {
    Widget chip(_Kind kind, String label, Color color) => FilterChip(
          label: Text(label),
          avatar: CircleAvatar(radius: 5, backgroundColor: color),
          showCheckmark: false,
          selected: _shown.contains(kind),
          onSelected: (on) => setState(() {
            on ? _shown.add(kind) : _shown.remove(kind);
          }),
        );

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        chip(_Kind.child, AppStrings.childBirthdaysShort, AppColors.coral),
        chip(_Kind.servant, AppStrings.servantBirthdaysShort, AppColors.sky),
        chip(_Kind.event, AppStrings.events, AppColors.gold),
      ],
    );
  }

  Widget _monthHeader() {
    return Row(
      children: [
        IconButton(
          tooltip: AppStrings.previousMonth,
          icon: const Icon(AppIcons.back),
          onPressed: () => _go(-1),
        ),
        Expanded(
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(
                    begin: Offset(0.25 * _slideDir, 0),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: Text(
                '${AppDateUtils.monthName(_month.month)} ${_month.year}',
                key: ValueKey(_month),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        // "Today" only shows when you are away from today.
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: _onToday()
              ? const SizedBox.shrink()
              : TextButton.icon(
                  onPressed: _today,
                  icon: const Icon(Icons.today_rounded, size: 18),
                  label: const Text(AppStrings.today),
                ),
        ),
        IconButton(
          tooltip: AppStrings.nextMonth,
          icon: const Icon(AppIcons.forward),
          onPressed: () => _go(1),
        ),
      ],
    );
  }

  bool _onToday() {
    final now = DateTime.now();
    return _month.year == now.year &&
        _month.month == now.month &&
        CalendarGrid.sameDay(_selected, now);
  }

  /// "5 أعياد ميلاد • 1 فعالية" for the visible month, counting up smoothly.
  Widget _monthSummary(CalendarData data) {
    final classNames = const <String, String>{};
    var birthdays = 0;
    var events = 0;
    final last = DateTime(_month.year, _month.month + 1, 0).day;
    for (var d = 1; d <= last; d++) {
      for (final i in _itemsOn(
        DateTime(_month.year, _month.month, d),
        data,
        classNames,
      )) {
        i.kind == _Kind.event ? events++ : birthdays++;
      }
    }

    Widget stat(int n, String label, Color color) =>
        TweenAnimationBuilder<double>(
          tween: Tween(end: n.toDouble()),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Text(
            '${v.round()} $label',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.readable(color),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: Row(
          key: ValueKey('$_month-$birthdays-$events'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (birthdays == 0 && events == 0)
              const Text(
                AppStrings.calendarMonthEmpty,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            if (birthdays > 0)
              stat(birthdays, AppStrings.calendarMonthBirthdays,
                  AppColors.coral),
            if (birthdays > 0 && events > 0)
              const Text('  •  ', style: TextStyle(color: AppColors.muted)),
            if (events > 0)
              stat(events, AppStrings.calendarMonthEvents, AppColors.gold),
          ],
        ),
      ),
    );
  }

  Widget _weekdayRow() {
    return Row(
      children: [
        for (final d in CalendarGrid.weekdayInitials)
          Expanded(
            child: Center(
              // Shrinks rather than wraps on a narrow phone.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  d,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _dayCell(DateTime day, List<_Item> items) {
    final isSelected = CalendarGrid.sameDay(day, _selected);
    final isToday = CalendarGrid.sameDay(day, DateTime.now());
    final isSaturday = day.weekday == DateTime.saturday;
    final kinds = items.map((i) => i.kind).toSet();

    Color dot(_Kind k) => switch (k) {
          _Kind.child => AppColors.coral,
          _Kind.servant => AppColors.sky,
          _Kind.event => AppColors.gold,
        };

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        if (!CalendarGrid.sameDay(day, _selected)) {
          HapticFeedback.selectionClick();
        }
        _selected = day;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: 46,
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.navy
              : isSaturday
                  ? AppColors.navy.withValues(alpha: 0.05)
                  : null,
          borderRadius: BorderRadius.circular(12),
          border: isToday && !isSelected
              ? Border.all(color: AppColors.navy, width: 1.5)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontSize: 14,
                fontWeight:
                    isToday || isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? Colors.white : AppColors.navy,
              ),
              child: Text('${day.day}', textDirection: TextDirection.ltr),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final k in _Kind.values)
                    if (kinds.contains(k))
                      // Dots pop in when they appear (month change, filters).
                      TweenAnimationBuilder<double>(
                        key: ValueKey(k),
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.elasticOut,
                        builder: (_, t, child) =>
                            Transform.scale(scale: t, child: child),
                        child: Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.white : dot(k),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legend() {
    Widget item(Color c, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 4, backgroundColor: c),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        );
    return Wrap(
      spacing: 14,
      children: [
        item(AppColors.coral, AppStrings.childBirthdaysShort),
        item(AppColors.sky, AppStrings.servantBirthdaysShort),
        item(AppColors.gold, AppStrings.events),
      ],
    );
  }

  Widget _tile(_Item item) {
    final e = item.event;
    // Birthdays are gold; an activity takes its kind's colour, as in «نشاطات».
    final color = e?.kind.color ?? AppColors.gold;
    final past = AppDateUtils.dateOnly(item.date)
        .isBefore(AppDateUtils.dateOnly(_now));
    return Opacity(
      key: ValueKey('calendar-tile-${item.kind.name}-${item.title}'),
      opacity: past ? 0.62 : 1,
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withValues(alpha: 0.35)),
        ),
        child: InkWell(
          onTap: item.onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 6, 10),
            child: Row(
              children: [
                DateCube(
                  date: item.date,
                  color: past ? AppColors.muted : color,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                if (e != null) ...[
                  const SizedBox(width: 6),
                  EventMoneyBadge(event: e, summary: item.summary),
                ],
                if (item.action != null) item.action!,
                if (item.onTap != null && e == null)
                  const Icon(AppIcons.forward, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
