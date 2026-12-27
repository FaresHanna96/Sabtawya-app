import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/class_colors.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/phone.dart';
import '../../core/utils/whatsapp.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/class_group_header.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/whatsapp_icon.dart';
import '../../data/models/event.dart';
import '../../data/services/excel_service.dart';
import 'event_look.dart' show daysUntil;
import 'payment_status.dart';

/// What the page can list: everyone, the booked (and, inside them, how far
/// their payment is) or those who have not booked. Each one's [label] is also
/// its tab in the Excel export, which holds the same children.
enum EventFilter {
  all(AppStrings.all),
  booked(AppStrings.bookedTab),
  notBooked(AppStrings.tripNotBooked),
  noPay(AppStrings.bookedNoPay),
  partial(AppStrings.partialPay),
  paid(AppStrings.paidInFull);

  const EventFilter(this.label);

  final String label;

  /// The booked, or one of their payment states.
  bool get inBooked =>
      this == booked || this == noPay || this == partial || this == paid;

  bool matches(ChildEventBalance b) => ExcelService.eventTabFilter[label]!(b);

  /// The export tab that holds this filter: a payment state is inside حاجزين.
  String get exportTab => inBooked ? AppStrings.bookedTab : label;
}

String _money(double v) => v.toStringAsFixed(0);

/// Cash / kitty totals for [ids] (every child when null).
Map<String, double> _methodSum(
  Map<String, Map<String, double>> byChild, [
  Iterable<String>? ids,
]) {
  final only = ids?.toSet();
  final sum = <String, double>{'cash': 0, 'tayo': 0};
  for (final e in byChild.entries) {
    if (only != null && !only.contains(e.key)) continue;
    sum['cash'] = sum['cash']! + (e.value['cash'] ?? 0);
    sum['tayo'] = sum['tayo']! + (e.value['tayo'] ?? 0);
  }
  return sum;
}

String _methodLine(Map<String, double> m) =>
    '${AppStrings.paymentMethodCash}\u00A0${_money(m['cash']!)}'
    '  •  ${AppStrings.paymentMethodTayo}\u00A0${_money(m['tayo']!)}';

/// Who still owes, for «تحصيل الفلوس»: those who paid nothing, else those
/// who paid part, else everyone.
EventFilter owingFilter(EventPaymentSummary money) => money.notPaid > 0
    ? EventFilter.noPay
    : money.started > 0
        ? EventFilter.partial
        : EventFilter.all;

/// The body of an activity's payments page: what the booked have paid, a name
/// search and the filters (both stay on screen while the list scrolls), then
/// the chosen children under their classes.
class EventPaymentsView extends StatefulWidget {
  const EventPaymentsView({
    super.key,
    required this.balances,
    required this.filter,
    required this.classes,
    required this.onOpen,
    required this.onPay,
    this.methodByChild = const {},
    this.phones = const {},
    this.whatsapps = const {},
    this.deadline,
    this.today,
  });

  /// «آخر ميعاد للدفع», shown in the money card; null for none.
  final DateTime? deadline;

  /// Today, for tests; null for the real date.
  final DateTime? today;

  /// Every child of the activity, in name order.
  final List<ChildEventBalance> balances;

  final ValueNotifier<EventFilter> filter;

  /// The classes in the order the app lists them.
  final List<({String id, String name})> classes;

  /// A tap on a child's line, or on «حجز»: their sheet, to pay or to book
  /// without paying.
  final ValueChanged<ChildEventBalance> onOpen;

  /// Takes a payment from a booked child who still owes. The button waits
  /// until it finishes.
  final Future<void> Function(ChildEventBalance) onPay;

  /// Collected so far per child, by payment method (`cash` / `tayo`).
  final Map<String, Map<String, double>> methodByChild;

  /// Who to ring for each child; no entry, no call button.
  final Map<String, String> phones;

  /// The WhatsApp number for each child ([WhatsApp.numberFor]); no entry, no
  /// button.
  final Map<String, String> whatsapps;

  @override
  State<EventPaymentsView> createState() => _EventPaymentsViewState();
}

class _EventPaymentsViewState extends State<EventPaymentsView> {
  final _scroll = ScrollController();
  final _summaryKey = GlobalKey();
  final _search = TextEditingController();

  /// Children whose payment is on its way.
  final _busy = <String>{};

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// A list scrolled far down starts again from its top, with the search and
  /// filters still in place.
  void _toListTop() {
    // No money card while searching: the list starts at the very top.
    final top = _summaryKey.currentContext?.size?.height ?? 0;
    if (_scroll.hasClients && _scroll.offset > top) {
      _scroll.jumpTo(top);
    }
  }

  void _select(EventFilter next) {
    if (next == widget.filter.value) return;
    Haptics.select();
    _toListTop();
    widget.filter.value = next;
  }

  /// Whatever was typed, the first name found is the one on screen.
  void _searchChanged() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  Future<void> _pay(ChildEventBalance b) async {
    if (_busy.contains(b.childId)) return;
    setState(() => _busy.add(b.childId));
    try {
      await widget.onPay(b);
    } finally {
      if (mounted) setState(() => _busy.remove(b.childId));
    }
  }

  /// [balances] whose name holds every word typed.
  List<ChildEventBalance> _found(Iterable<ChildEventBalance> balances) {
    final words = ArabicSort.key(_search.text).split(' ');
    return balances.where((b) {
      final name = ArabicSort.key(b.childName);
      return words.every(name.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final balances = widget.balances;
    final counts = {
      for (final f in EventFilter.values) f: balances.where(f.matches).length,
    };
    // Where pinned filters would leave little room for the list (a phone held
    // sideways, or large text on a small one) they scroll with the page.
    final pin = MediaQuery.sizeOf(context).height >=
        MediaQuery.textScalerOf(context).scale(500);
    // A free activity is bookings only: no payment states, no deadline.
    final free = balances.isNotEmpty && balances.every((b) => b.cost <= 0);

    // Laid out again whenever the keyboard changes the page's height.
    return LayoutBuilder(builder: (context, _) {
      // Read from the screen itself: the page's Scaffold has already taken the
      // keyboard out of MediaQuery.
      final keyboard = View.of(context).viewInsets.bottom > 0;
      // While searching, the names get the room: with the keyboard open, the
      // money card and the filters would fill all that is left above it.
      final searching = keyboard || _search.text.isNotEmpty;
      return _page(
        counts: counts,
        pin: pin || keyboard,
        free: free,
        showSummary: !searching,
        showFilters: !keyboard,
      );
    });
  }

  Widget _page({
    required Map<EventFilter, int> counts,
    required bool pin,
    required bool free,
    required bool showSummary,
    required bool showFilters,
  }) {
    final balances = widget.balances;
    return ValueListenableBuilder<EventFilter>(
      valueListenable: widget.filter,
      builder: (context, selected, _) {
        final shown = _found(balances.where(selected.matches));
        final filters = ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _searchField(),
                if (showFilters) ...[
                  const SizedBox(height: 8),
                  _GroupSwitch(
                    counts: counts,
                    selected: selected,
                    onSelect: _select,
                  ),
                ],
                // Only the booked have a payment state.
                if (showFilters && selected.inBooked && !free) ...[
                  const SizedBox(height: 8),
                  _StateChips(
                    counts: counts,
                    selected: selected,
                    onSelect: _select,
                  ),
                ],
              ],
            ),
          ),
        );
        return CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              // Hidden, not removed: the search box keeps its place and focus.
              child: Visibility(
                visible: showSummary,
                child: Padding(
                  key: _summaryKey,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _CollectionSummary(
                    balances: balances,
                    methods: widget.methodByChild.isEmpty
                        ? null
                        : _methodSum(widget.methodByChild),
                    footer: widget.deadline == null || free
                        ? null
                        : _DeadlineLine(
                            day: widget.deadline!,
                            overdue: daysUntil(widget.deadline!,
                                        today: widget.today) <
                                    0 &&
                                EventPaymentSummary.of(balances).unpaid > 0,
                          ),
                  ),
                ),
              ),
            ),
            if (pin)
              PinnedHeaderSliver(child: filters)
            else
              SliverToBoxAdapter(child: filters),
            if (shown.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: EmptyState(
                    icon: Icons.payments_outlined,
                    title: AppStrings.nobodyHere,
                    body: AppStrings.nobodyHereBody,
                  ),
                ),
              )
            else ...[
              // The money of one payment state; the card covers the rest.
              if (selected.inBooked && selected != EventFilter.booked)
                SliverToBoxAdapter(child: _stateTotals(shown)),
              ..._list(selected, shown),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ],
        );
      },
    );
  }

  Widget _searchField() => TextField(
        controller: _search,
        onChanged: (_) => _searchChanged(),
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          hintText: AppStrings.searchEventHint,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: AppStrings.clearSelection,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    _search.clear();
                    _searchChanged();
                  },
                ),
        ),
      );

  Widget _stateTotals(List<ChildEventBalance> shown) {
    final expected = shown.fold<double>(0, (s, b) => s + b.cost);
    final collected = shown.fold<double>(0, (s, b) => s + b.totalPaid);
    final remaining = expected - collected;
    const muted = TextStyle(fontSize: 12.5, color: AppColors.muted);
    TextSpan strong(String text, Color color) => TextSpan(
          text: text,
          style: TextStyle(fontWeight: FontWeight.w800, color: color),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: muted,
              children: [
                const TextSpan(text: '${AppStrings.collected} '),
                strong(_money(collected), AppColors.oliveText),
                TextSpan(text: ' من ${_money(expected)}'),
                if (remaining > 0) ...[
                  const TextSpan(text: '  •  ${AppStrings.remaining} '),
                  strong(_money(remaining), AppColors.danger),
                ],
                const TextSpan(text: ' ج.م'),
              ],
            ),
          ),
          if (widget.methodByChild.isNotEmpty)
            Text(
              _methodLine(_methodSum(
                widget.methodByChild,
                shown.map((b) => b.childId),
              )),
              style: muted,
            ),
        ],
      ),
    );
  }

  /// A heading and one white block of lines for each class.
  List<Widget> _list(EventFilter selected, List<ChildEventBalance> shown) {
    final names = {for (final c in widget.classes) c.id: c.name};
    final groups = groupByClass(
      shown,
      (b) => b.classId,
      [for (final c in widget.classes) c.id],
    );
    var row = 0;
    // Each line's place down the whole list, for the entrance order.
    final firsts = [for (final (_, g) in groups) (row += g.length) - g.length];
    return [
      for (final (i, (classId, group)) in groups.indexed) ...[
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            // The shared header gives the name half the line: very large text
            // would cut it, so it grows a little less here.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: ClassGroupHeader(
                name: names[classId] == null
                    ? AppStrings.unknownClass
                    : AppStrings.classHeading(names[classId]!),
                count: group.length,
                accent: classAccent(classId),
              ),
            ),
          ),
        ),
        _classBlock(selected, group, firsts[i]),
      ],
    ];
  }

  Widget _classBlock(
    EventFilter selected,
    List<ChildEventBalance> group,
    int first,
  ) =>
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: DecoratedSliver(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE9EAF0)),
          ),
          sliver: SliverList.separated(
            itemCount: group.length,
            separatorBuilder: (_, __) => const Divider(
              height: 1,
              indent: 12,
              endIndent: 12,
            ),
            itemBuilder: (_, i) {
              final b = group[i];
              return KeyedSubtree(
                // Keyed by filter too, so a new filter's lines slide in.
                key: ValueKey((selected, b.childId)),
                child: staggered(
                  first + i,
                  _BalanceRow(
                    balance: b,
                    busy: _busy.contains(b.childId),
                    onTap: () => widget.onOpen(b),
                    onPay: () => _pay(b),
                    phone: widget.phones[b.childId],
                    whatsapp: widget.whatsapps[b.childId],
                  ),
                ),
              );
            },
          ),
        ),
      );
}

// ---------------------------------------------------------------------------

/// Everyone, the booked, and those who have not booked: one of the three.
class _GroupSwitch extends StatelessWidget {
  const _GroupSwitch({
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  final Map<EventFilter, int> counts;
  final EventFilter selected;
  final ValueChanged<EventFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    final current = selected.inBooked ? EventFilter.booked : selected;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.18)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final f in const [
              EventFilter.all,
              EventFilter.booked,
              EventFilter.notBooked,
            ])
              Expanded(
                child: _Choice(
                  key: ValueKey('filter-${f.name}'),
                  filter: f,
                  count: counts[f]!,
                  selected: current == f,
                  color: AppColors.navy,
                  background: AppColors.card,
                  onTap: () => onSelect(f),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The payment states of the booked, which add up to them, over a bar of
/// their shares. A second tap on the chosen one goes back to all the booked.
class _StateChips extends StatelessWidget {
  const _StateChips({
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  final Map<EventFilter, int> counts;
  final EventFilter selected;
  final ValueChanged<EventFilter> onSelect;

  static const _states = [
    (EventFilter.noPay, PayState.booked),
    (EventFilter.partial, PayState.partial),
    (EventFilter.paid, PayState.paid),
  ];

  @override
  Widget build(BuildContext context) {
    final chosen = _states.any((s) => s.$1 == selected);
    final total = _states.fold<int>(0, (n, s) => n + counts[s.$1]!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (f, state)) in _states.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _StateChoice(
                    key: ValueKey('filter-${f.name}'),
                    filter: f,
                    state: state,
                    count: counts[f]!,
                    selected: selected == f,
                    faded: chosen && selected != f,
                    onTap: () =>
                        onSelect(selected == f ? EventFilter.booked : f),
                  ),
                ),
              ],
            ],
          ),
        ),
        // How the booked split between the states, in their colours.
        if (total > 0) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  for (final (i, (f, state)) in _states.indexed)
                    if (counts[f]! > 0)
                      Expanded(
                        flex: counts[f]!,
                        child: Container(
                          margin: EdgeInsetsDirectional.only(
                            start: i == 0 ? 0 : 2,
                          ),
                          color: state.color.withValues(
                            alpha: chosen && selected != f ? 0.25 : 0.8,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        // What a tap does: choose a state, or (on the chosen one) go back.
        Row(
          children: [
            Icon(
              chosen ? Icons.undo_rounded : Icons.touch_app_outlined,
              size: 15,
              color: AppColors.muted,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                chosen
                    ? AppStrings.tapAgainForAllBooked
                    : AppStrings.tapToFilter,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One payment state to filter by: its icon, count and name on a small raised
/// button of its colour, filled when chosen; the others fade back.
class _StateChoice extends StatelessWidget {
  const _StateChoice({
    super.key,
    required this.filter,
    required this.state,
    required this.count,
    required this.selected,
    required this.faded,
    required this.onTap,
  });

  final EventFilter filter;
  final PayState state;
  final int count;
  final bool selected;
  final bool faded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = state.color;
    final ink = selected ? Colors.white : color;
    final radius = BorderRadius.circular(12);
    return Semantics(
      button: true,
      selected: selected,
      label: '${filter.label}، $count',
      excludeSemantics: true,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: faded ? 0.55 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: selected ? color : state.tint,
            borderRadius: radius,
            border: Border.all(
              color: selected ? color : color.withValues(alpha: 0.45),
            ),
            // Raised even when not chosen, so it reads as a button.
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: selected ? 0.3 : 0.18),
                blurRadius: selected ? 8 : 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: ConstrainedBox(
                // Small, but still easy to hit with a finger.
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        children: [
                          Icon(
                            selected ? Icons.check_rounded : state.icon,
                            size: 14,
                            color: ink,
                          ),
                          Text(
                            '$count',
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        filter.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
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
        ),
      ),
    );
  }
}

/// One part of the group switch: its count over its name, filled with
/// [color] when chosen.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.filter,
    required this.count,
    required this.selected,
    required this.color,
    required this.background,
    required this.onTap,
  });

  final EventFilter filter;
  final int count;
  final bool selected;
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? Colors.white : color;
    final radius = BorderRadius.circular(11);
    final style = TextStyle(
      fontSize: 13,
      height: 1.3,
      fontWeight: FontWeight.w700,
      color: ink,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '${filter.label}، $count',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? color : background,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('$count', style: style.copyWith(fontSize: 18)),
                  Text(
                    filter.label,
                    textAlign: TextAlign.center,
                    style: style,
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

// ---------------------------------------------------------------------------

/// What the booked have paid of what they owe, over a bar, what is still to
/// come (or that everything is in) and how the money came in.
class _CollectionSummary extends StatelessWidget {
  const _CollectionSummary({
    required this.balances,
    this.methods,
    this.footer,
  });

  final Widget? footer;

  final List<ChildEventBalance> balances;

  /// Cash / kitty totals; null when not known.
  final Map<String, double>? methods;

  @override
  Widget build(BuildContext context) {
    final money = EventPaymentSummary.of(balances);
    final Widget body;
    var done = false;
    final free = balances.isNotEmpty && balances.every((b) => b.cost <= 0);
    if (free) {
      // Nothing to collect: who booked, and that it is free.
      done = money.booked > 0;
      body = Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.navyTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.event_seat_rounded,
              color: AppColors.navy,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppStrings.eventFreeBooked(money.booked),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ),
        ],
      );
    } else if (money.booked == 0) {
      body = Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.navyTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.event_seat_rounded,
              color: AppColors.navy,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  AppStrings.nobodyBooked,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                if (balances.isNotEmpty)
                  Text(
                    AppStrings.costEach(_money(balances.first.cost)),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    } else {
      final share = money.expected > 0
          ? (money.collected / money.expected).clamp(0.0, 1.0)
          : 0.0;
      final left =
          (money.expected - money.collected).clamp(0.0, double.infinity);
      done = left <= 0;
      final accent = done ? AppColors.success : AppColors.olive;
      // The ring fills and the collected amount counts up together.
      body = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, t, __) => Row(
          children: [
            ProgressRing(
              value: share * t,
              color: accent,
              size: 52,
              stroke: 6,
              child: done
                  ? Icon(
                      Icons.celebration_rounded,
                      color: AppColors.success,
                      size: 22 * t.clamp(0.5, 1.0),
                    )
                  : Text(
                      '${(share * t * 100).round()}%',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.oliveText,
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                      children: [
                        const TextSpan(text: '${AppStrings.collected} '),
                        TextSpan(
                          text: _money(money.collected * t),
                          style: TextStyle(
                            fontSize: 20,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color:
                                done ? AppColors.success : AppColors.oliveText,
                          ),
                        ),
                        TextSpan(
                          text:
                              ' ${AppStrings.ofAmount(_money(money.expected))}',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      _SoftChip(
                        icon: done
                            ? Icons.check_circle_rounded
                            : Icons.hourglass_bottom_rounded,
                        text: done
                            ? AppStrings.allCollected
                            : AppStrings.leftShort(_money(left)),
                        color: done ? AppColors.success : AppColors.warningText,
                        background: done ? AppColors.card : AppColors.goldTint,
                        strong: true,
                      ),
                      _SoftChip(
                        icon: Icons.groups_rounded,
                        text: AppStrings.fromBooked(money.booked),
                      ),
                      if (methods != null) ...[
                        _SoftChip(
                          icon: Icons.payments_rounded,
                          text: '${AppStrings.paymentMethodCash} '
                              '${_money(methods!['cash']!)}',
                        ),
                        _SoftChip(
                          icon: Icons.account_balance_wallet_rounded,
                          text: '${AppStrings.paymentMethodTayo} '
                              '${_money(methods!['tayo']!)}',
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: done
              ? AppColors.success.withValues(alpha: 0.25)
              : const Color(0xFFE9EAF0),
        ),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            done ? AppColors.successTint : AppColors.oliveTint,
            AppColors.card,
          ],
        ),
      ),
      child: footer == null
          ? body
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [body, footer!],
            ),
    );
  }
}

/// The payment deadline under the money card; coral once it has passed and
/// someone booked still owes.
class _DeadlineLine extends StatelessWidget {
  const _DeadlineLine({required this.day, required this.overdue});

  final DateTime day;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final color = overdue ? AppColors.coralText : AppColors.muted;
    return Padding(
      key: const ValueKey('payments-deadline'),
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Icon(Icons.event_busy_rounded, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${AppStrings.paymentDeadline}: ${AppDateUtils.formatDate(day)}'
              '${overdue ? ' • ${AppStrings.paymentOverdue}' : ''}',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small rounded label with an icon, for the summary's facts.
class _SoftChip extends StatelessWidget {
  const _SoftChip({
    required this.icon,
    required this.text,
    this.color = AppColors.navy,
    this.background = AppColors.card,
    this.strong = false,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color background;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 1, 8, 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// One child's lines: the name beside the call and WhatsApp buttons, then
/// where they stand beside the button for the next step (book, or pay). Two
/// lines, so the name and the words have room on a small phone.
class _BalanceRow extends StatelessWidget {
  const _BalanceRow({
    required this.balance,
    required this.busy,
    required this.onTap,
    required this.onPay,
    this.phone,
    this.whatsapp,
  });

  final ChildEventBalance balance;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onPay;

  /// When set, a call button is shown beside the name.
  final String? phone;

  /// When set (in international form), a WhatsApp button is shown there too.
  final String? whatsapp;

  @override
  Widget build(BuildContext context) {
    final state = PayState.of(balance);
    final status = switch (state) {
      PayState.notBooked => AppStrings.tripNotBooked,
      PayState.booked => AppStrings.bookedNoPay,
      PayState.paid =>
        balance.cost <= 0 ? AppStrings.freeBookedPill : AppStrings.paidInFull,
      PayState.partial => AppStrings.paidAndLeft(
          _money(balance.totalPaid),
          _money(balance.remaining),
        ),
    };
    // The theme's buttons are full width; these sit on the line. Soft and
    // rounded, so a long list of them stays calm and the names lead.
    ButtonStyle step({required bool outlined}) => ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(
            outlined ? AppColors.card : AppColors.navyTint,
          ),
          foregroundColor: const WidgetStatePropertyAll(AppColors.navy),
          side: WidgetStatePropertyAll(
            BorderSide(
              color: AppColors.navy.withValues(alpha: outlined ? 0.35 : 0.08),
            ),
          ),
          elevation: const WidgetStatePropertyAll(0),
          minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
          padding: const WidgetStatePropertyAll(
            EdgeInsetsDirectional.fromSTEB(10, 0, 14, 0),
          ),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
    const spinner = SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: AppColors.navy,
      ),
    );

    // Soft round buttons: two of them share the name's line.
    ButtonStyle round(Color tint) => IconButton.styleFrom(
          backgroundColor: tint,
          minimumSize: const Size(36, 36),
          fixedSize: const Size(36, 36),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        );

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 10, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusAvatar(name: balance.childName, state: state),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            balance.childName,
                            style: const TextStyle(
                              fontSize: 14.5,
                              height: 1.35,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (phone != null) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            icon: const Icon(Icons.call_rounded, size: 19),
                            color: AppColors.success,
                            style: round(AppColors.successTint),
                            tooltip: AppStrings.call,
                            onPressed: () => callNumber(phone!),
                          ),
                        ],
                        if (whatsapp != null) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            icon: const WhatsAppIcon(size: 19),
                            style: round(const Color(0xFFE6F7EC)),
                            tooltip: AppStrings.whatsapp,
                            onPressed: () => launchUrl(
                              WhatsApp.link(whatsapp!),
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    // The button drops under the state when both do not fit
                    // (a small phone, or large text).
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusPill(state: state, text: status),
                        if (state == PayState.notBooked)
                          OutlinedButton.icon(
                            key: ValueKey('book-${balance.childId}'),
                            onPressed: onTap,
                            style: step(outlined: true),
                            icon: const Icon(
                              Icons.bookmark_add_outlined,
                              size: 17,
                            ),
                            label: const Text(AppStrings.bookAction),
                          )
                        else if (state != PayState.paid)
                          FilledButton.icon(
                            key: ValueKey('pay-${balance.childId}'),
                            onPressed: busy ? null : onPay,
                            style: step(outlined: false),
                            icon: busy
                                ? spinner
                                : const Icon(Icons.add_rounded, size: 18),
                            label: Text(
                              state == PayState.booked
                                  ? AppStrings.startPayAction
                                  : AppStrings.payAction,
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
    );
  }
}
