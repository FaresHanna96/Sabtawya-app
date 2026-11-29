import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/class_colors.dart';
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

/// What the page can list: everyone, the booked (and, inside them, how far
/// their payment is) or those who have not booked.
enum EventFilter {
  all(AppStrings.all, AppStrings.all),
  booked(AppStrings.bookedTab, AppStrings.bookedTab),
  notBooked(AppStrings.tripNotBooked, AppStrings.notPaidTab),
  noPay(AppStrings.bookedNoPay, AppStrings.notPaidTab),
  partial(AppStrings.partialPay, AppStrings.partialPay),
  paid(AppStrings.paidInFull, AppStrings.paidInFull);

  const EventFilter(this.label, this.exportTab);

  final String label;

  /// The closest of [ExcelService.eventTabs], pre-ticked when exporting.
  final String exportTab;

  /// The booked, or one of their payment states.
  bool get inBooked =>
      this == booked || this == noPay || this == partial || this == paid;

  bool matches(ChildEventBalance b) => switch (this) {
        all => true,
        booked => b.isBooked,
        notBooked => !b.isBooked,
        noPay => b.isBooked && !b.isPaid,
        // Same rules as the Excel export.
        partial || paid => ExcelService.eventTabFilter[exportTab]!(b),
      };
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
  });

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
    final top = _summaryKey.currentContext?.size?.height;
    if (top != null && _scroll.hasClients && _scroll.offset > top) {
      _scroll.jumpTo(top);
    }
  }

  void _select(EventFilter next) {
    if (next == widget.filter.value) return;
    Haptics.select();
    _toListTop();
    widget.filter.value = next;
  }

  void _searchChanged() {
    _toListTop();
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
                const SizedBox(height: 8),
                _GroupSwitch(
                  counts: counts,
                  selected: selected,
                  onSelect: _select,
                ),
                // Only the booked have a payment state.
                if (selected.inBooked) ...[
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
              child: Padding(
                key: _summaryKey,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: _CollectionSummary(
                  balances: balances,
                  methods: widget.methodByChild.isEmpty
                      ? null
                      : _methodSum(widget.methodByChild),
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
                    body: '',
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
                  stacked: true,
                  onTap: () => onSelect(f),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The payment states of the booked, which add up to them. A second tap on
/// the chosen one goes back to all the booked.
class _StateChips extends StatelessWidget {
  const _StateChips({
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  final Map<EventFilter, int> counts;
  final EventFilter selected;
  final ValueChanged<EventFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.touch_app_outlined, size: 15, color: AppColors.muted),
            SizedBox(width: 4),
            Expanded(
              child: Text(
                AppStrings.tapToFilter,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (f, color, background)) in const [
                (EventFilter.noPay, AppColors.skyText, AppColors.skyTint),
                (
                  EventFilter.partial,
                  AppColors.warningText,
                  AppColors.goldTint
                ),
                (EventFilter.paid, AppColors.success, AppColors.successTint),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _Choice(
                    key: ValueKey('filter-${f.name}'),
                    filter: f,
                    count: counts[f]!,
                    selected: selected == f,
                    color: color,
                    background: background,
                    onTap: () =>
                        onSelect(selected == f ? EventFilter.booked : f),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One filter button, its count and name. A [stacked] one is a part of the
/// group switch; the others stand alone as raised, outlined buttons with a
/// circle to tick, so they read as something to tap. Chosen, either fills with
/// its colour.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.filter,
    required this.count,
    required this.selected,
    required this.color,
    required this.background,
    required this.onTap,
    this.stacked = false,
  });

  final EventFilter filter;
  final int count;
  final bool selected;
  final Color color;
  final Color background;
  final VoidCallback onTap;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? Colors.white : color;
    final radius = BorderRadius.circular(stacked ? 11 : 14);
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
        elevation: stacked || selected ? 0 : 2,
        shadowColor: color.withValues(alpha: 0.4),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side:
              stacked ? BorderSide.none : BorderSide(color: color, width: 1.3),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: stacked
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('$count', style: style.copyWith(fontSize: 18)),
                        Text(
                          filter.label,
                          textAlign: TextAlign.center,
                          style: style,
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 5,
                          children: [
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 17,
                              color: ink,
                            ),
                            Text('$count', style: style.copyWith(fontSize: 17)),
                          ],
                        ),
                        Text(
                          filter.label,
                          textAlign: TextAlign.center,
                          style: style.copyWith(fontSize: 12.5),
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
  const _CollectionSummary({required this.balances, this.methods});

  final List<ChildEventBalance> balances;

  /// Cash / kitty totals; null when not known.
  final Map<String, double>? methods;

  @override
  Widget build(BuildContext context) {
    final money = EventPaymentSummary.of(balances);
    const muted = TextStyle(fontSize: 12.5, color: AppColors.muted);
    final Widget body;
    if (money.booked == 0) {
      body = Column(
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
            Text(AppStrings.costEach(_money(balances.first.cost)),
                style: muted),
        ],
      );
    } else {
      final share = money.expected > 0
          ? (money.collected / money.expected).clamp(0.0, 1.0)
          : 0.0;
      final left =
          (money.expected - money.collected).clamp(0.0, double.infinity);
      final done = left <= 0;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              // The collected amount counts up.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: money.collected),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: _money(v),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.oliveText,
                        ),
                      ),
                      TextSpan(
                        text: ' ${AppStrings.ofAmount(_money(money.expected))}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Text(
                done
                    ? AppStrings.allCollected
                    : AppStrings.leftShort(_money(left)),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: done ? AppColors.success : AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 7,
              color: done ? AppColors.success : AppColors.olive,
              backgroundColor: AppColors.navy.withValues(alpha: 0.1),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              AppStrings.fromBooked(money.booked),
              if (methods != null) _methodLine(methods!),
            ].join('  •  '),
            style: muted,
          ),
        ],
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: body,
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
    final booked = balance.isBooked;
    final paid = booked && balance.remaining <= 0;
    final (status, color) = !booked
        ? (AppStrings.tripNotBooked, AppColors.muted)
        : paid
            ? (AppStrings.paidInFull, AppColors.success)
            : !balance.isPaid
                ? (AppStrings.bookedNoPay, AppColors.skyText)
                : (
                    AppStrings.paidAndLeft(
                      _money(balance.totalPaid),
                      _money(balance.remaining),
                    ),
                    AppColors.warningText,
                  );
    // The theme's buttons are full width; these sit on the line, both the
    // same shape so they make one column down the list.
    ButtonStyle step({Color? background, Color? foreground}) =>
        FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          minimumSize: const Size(132, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(
            fontFamily: AppTheme.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        );
    final spinner = const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2),
    );

    // Compact: two of them share the name's line.
    const iconBox = BoxConstraints(minWidth: 44, minHeight: 40);
    // Without the extra tap padding, so more names fit on the screen.
    final tight = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 8, 8),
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
                  if (phone != null)
                    IconButton(
                      icon: const Icon(Icons.call, size: 22),
                      color: AppColors.success,
                      padding: EdgeInsets.zero,
                      style: tight,
                      constraints: iconBox,
                      tooltip: AppStrings.call,
                      onPressed: () => callNumber(phone!),
                    ),
                  if (whatsapp != null)
                    IconButton(
                      icon: const WhatsAppIcon(size: 22),
                      padding: EdgeInsets.zero,
                      style: tight,
                      constraints: iconBox,
                      tooltip: AppStrings.whatsapp,
                      onPressed: () => launchUrl(
                        WhatsApp.link(whatsapp!),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          if (paid) ...[
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Icon(Icons.check_circle,
                                  size: 14, color: color),
                            ),
                            const TextSpan(text: ' '),
                          ],
                          TextSpan(text: status),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: color,
                        fontWeight: booked ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (!booked) ...[
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      key: ValueKey('book-${balance.childId}'),
                      onPressed: onTap,
                      style: step(
                        background: AppColors.navyTint,
                        foreground: AppColors.navy,
                      ),
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: const Text(AppStrings.bookAction),
                    ),
                  ] else if (!paid) ...[
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      key: ValueKey('pay-${balance.childId}'),
                      onPressed: busy ? null : onPay,
                      style: step(),
                      icon: busy
                          ? spinner
                          : const Icon(Icons.add_rounded, size: 18),
                      label: const Text(AppStrings.payAction),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
