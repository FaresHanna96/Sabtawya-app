import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/event.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/event_repository.dart';
import '../../data/services/excel_service.dart';
import '../../data/services/file_service.dart';
import '../../state/session_controller.dart';
import 'add_payment_sheet.dart';
import 'event_payments_view.dart';
import 'payment_contacts.dart';
import 'payment_sheet_view.dart';

export 'add_payment_sheet.dart' show NewPayment, showAddPaymentSheet;

/// The payments part of an activity's page: every child's balance, the
/// filters, paying, reserving and the Excel export. The shell
/// ([EventDetailScreen]) puts the export button in its bar and calls [export].
class EventPaymentsTab extends StatefulWidget {
  const EventPaymentsTab({
    super.key,
    required this.event,
    this.canManage = false,
    this.filter,
  });

  final Event event;

  /// What the list shows, when the page decides it (the overview's money
  /// step opens it on who still owes); else the tab keeps its own.
  final ValueNotifier<EventFilter>? filter;

  /// The admin or the activity's leader: every class, and any payment.
  final bool canManage;

  @override
  State<EventPaymentsTab> createState() => EventPaymentsTabState();
}

class EventPaymentsTabState extends State<EventPaymentsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static const _repository = EventRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<List<ChildEventBalance>>>();

  /// What the list is showing.
  final _ownFilter = ValueNotifier<EventFilter>(EventFilter.all);
  ValueNotifier<EventFilter> get _filter => widget.filter ?? _ownFilter;

  @override
  void didUpdateWidget(covariant EventPaymentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Learnt that I lead it: read again, with every class this time.
    if (oldWidget.canManage != widget.canManage) _reload();
  }

  /// Every class, when I run the activity (for the class chips).
  List<SchoolClass>? _allClasses;

  @override
  void dispose() {
    exporting.dispose();
    _ownFilter.dispose();
    super.dispose();
  }

  /// Collected so far, by payment method (`cash` / `tayo`).
  Map<String, Map<String, double>> _byChild = const {};

  /// Call and WhatsApp numbers: read once, not on every reload.
  final _contacts = PaymentContacts(() => const ChildRepository().all());

  Future<List<ChildEventBalance>> _load() async {
    final session = context.read<SessionController>();
    // Only the children whose payments this person sees: another class's
    // would all look unpaid. Whoever runs the activity sees every class.
    final manage = widget.canManage;
    final balances = [
      for (final b in await _repository.balances(widget.event.id))
        if (manage || session.canHandleEvents(b.classId)) b,
    ];
    if (manage && _allClasses == null) {
      try {
        _allClasses = await const ClassRepository().list();
      } catch (_) {
        // Only the chips miss the other classes.
      }
    }
    await _contacts.load();
    try {
      _byChild = await _repository.methodTotalsByChild(widget.event.id);
    } catch (_) {
      _byChild = const {}; // the split is an extra; never block the list
    }
    return balances;
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  /// True while the Excel file is being made (the shell shows a spinner).
  final exporting = ValueNotifier<bool>(false);

  /// Asks which statuses to include (the filter being viewed is pre-ticked),
  /// then shares an Excel file with one sheet per chosen status.
  Future<void> export() async {
    if (exporting.value) return;
    exporting.value = true;
    try {
      final balances = await _load();
      if (!mounted) return;
      final picked = await showModalBottomSheet<List<String>>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _ExportStatusSheet(
          counts: ExcelService.eventTabCounts(balances),
          initial: _filter.value.exportTab,
        ),
      );
      if (picked == null || picked.isEmpty || !mounted) return;
      final names = {
        for (final c in context.read<SessionController>().visibleClasses)
          c.classId: c.className,
      };
      final bytes = ExcelService.eventWorkbook(
        balances: balances,
        methodByChild: _byChild,
        phones: _contacts.phones,
        classNameOf: (id) => names[id] ?? AppStrings.unknown,
        tabs: picked,
        eventName: widget.event.title,
      );
      // "اسم الرحلة - تاريخ الرحلة - الحالة.xlsx"
      final name = [
        widget.event.title,
        AppDateUtils.toIsoDate(widget.event.eventDate),
        picked.join(' + '),
      ].join(' - ').replaceAll(RegExp(r'[\/:*?"<>|]'), '-').trim();
      await FileService.saveAndShare(
        fileName: '$name.xlsx',
        bytes: bytes,
      );
      if (mounted) Ui.success(context, AppStrings.exportDone);
    } catch (e) {
      if (mounted) Ui.error(context, e);
    } finally {
      exporting.value = false;
    }
  }

  void _openPayments(ChildEventBalance balance) {
    showChildPaymentSheet(
      context,
      event: widget.event,
      balance: balance,
      canManage: widget.canManage,
      onChanged: _reload,
    );
  }

  /// «دفعة جديدة»: the payment dialog, limited to what is still owed
  /// (read again, in case someone else took money meanwhile).
  Future<void> _pay(ChildEventBalance balance) async {
    var owed = 0.0;
    final read = await Ui.runGuarded(context, () async {
      final paid = await _repository.payments(widget.event.id, balance.childId);
      owed = balance.cost - paid.fold<double>(0, (s, p) => s + p.amount);
    });
    if (!read || !mounted) return;
    if (owed <= 0) return _reload();
    final result = await showAddPaymentSheet(
      context,
      maxAmount: owed,
      childName: balance.childName,
    );
    if (result == null || !mounted) return;
    await Ui.runGuarded(
      context,
      () => _repository.addPayment(
        widget.event.id,
        balance.childId,
        result.amount,
        paymentMethod: result.method,
        notes: result.notes,
      ),
      successMessage: AppStrings.paymentSaved,
    );
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _children();
  }

  Widget _children() => AsyncSection<List<ChildEventBalance>>(
        key: _sectionKey,
        load: _load,
        builder: (context, balances, reload) {
          if (balances.isEmpty) {
            return Column(
              children: [
                const Expanded(
                  child: Center(
                    child: EmptyState(
                      icon: Icons.groups_outlined,
                      title: AppStrings.noChildren,
                      body: AppStrings.noChildrenBody,
                    ),
                  ),
                ),
              ],
            );
          }

          final session = context.read<SessionController>();
          return EventPaymentsView(
            balances: balances,
            filter: _filter,
            classes: widget.canManage && _allClasses != null
                ? [
                    for (final c in _allClasses!)
                      if (balances.any((b) => b.classId == c.id))
                        (id: c.id, name: c.name),
                  ]
                : [
                    for (final c in session.visibleClasses)
                      if (session.canHandleEvents(c.classId))
                        (id: c.classId, name: c.className),
                  ],
            methodByChild: _byChild,
            phones: _contacts.phones,
            whatsapps: _contacts.whatsapps,
            deadline: widget.event.paymentDeadline,
            onOpen: _openPayments,
            onPay: _pay,
          );
        },
      );
}

// ---------------------------------------------------------------------------
// Payment history bottom sheet
// ---------------------------------------------------------------------------

/// The same sheet the event tab opens for a child: pay, see the payments, or
/// reserve without paying. [onChanged] runs after any change. [closeOnBook]
/// closes it after booking or paying, done or refused (from the attendance
/// list, where the servant goes on to the next child). What happened is said
/// on [messages], the page under the sheet, when that page has its own place
/// for messages.
Future<void> showChildPaymentSheet(
  BuildContext context, {
  required Event event,
  required ChildEventBalance balance,
  required VoidCallback onChanged,
  bool canManage = false,
  bool closeOnBook = false,
  BuildContext? messages,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // Over the bottom bar, so its buttons and payments are never hidden.
      useRootNavigator: true,
      useSafeArea: true,
      builder: (_) => _PaymentHistorySheet(
        event: event,
        balance: balance,
        canManage: canManage,
        closeOnBook: closeOnBook,
        messages: messages,
        onChanged: onChanged,
      ),
    );

class _PaymentHistorySheet extends StatefulWidget {
  const _PaymentHistorySheet({
    required this.event,
    required this.balance,
    required this.onChanged,
    this.canManage = false,
    this.closeOnBook = false,
    this.messages,
  });

  final Event event;
  final ChildEventBalance balance;
  final VoidCallback onChanged;
  final bool canManage;
  final bool closeOnBook;
  final BuildContext? messages;

  @override
  State<_PaymentHistorySheet> createState() => _PaymentHistorySheetState();
}

class _PaymentHistorySheetState extends State<_PaymentHistorySheet> {
  static const _repository = EventRepository();

  List<EventPayment>? _payments;
  bool _loading = true;
  String? _error;

  BuildContext get _messages {
    final page = widget.messages;
    return page != null && page.mounted ? page : context;
  }

  /// Booked without paying; flips locally after reserve / cancel.
  late bool _reserved = widget.balance.reserved;

  Future<void> _toggleReservation() async {
    if (_reserved) {
      final yes = await Ui.confirm(
        context,
        title: AppStrings.cancelReservation,
        message: AppStrings.cancelReservationBody(widget.event.kind.theLabel),
        destructive: true,
      );
      if (!yes || !mounted) return;
    }
    final cancel = _reserved;
    final ok = await Ui.runGuarded(
      _messages,
      () => cancel
          ? _repository.unreserve(widget.event.id, widget.balance.childId)
          : _repository.reserve(widget.event.id, widget.balance.childId),
      successMessage: cancel
          ? AppStrings.reservationCancelled
          : widget.messages == null
              ? AppStrings.reservedSaved
              // Away from the event's own page, so say which event.
              : AppStrings.reservedIn(widget.event.title),
    );
    if (!mounted) return;
    if (ok) setState(() => _reserved = !cancel);
    // Refused: a co-servant may have booked it meanwhile, so read it again.
    if (ok || widget.closeOnBook) widget.onChanged();
    if (widget.closeOnBook && !cancel) Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p =
          await _repository.payments(widget.event.id, widget.balance.childId);
      if (mounted) setState(() => _payments = p);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(EventPayment payment) async {
    final confirmed = await Ui.confirm(
      context,
      title: AppStrings.deletePayment,
      message: AppStrings.confirmDeletePayment,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await Ui.runGuarded(
      context,
      () => _repository.deletePayment(payment.id),
      successMessage: AppStrings.paymentDeleted,
    );
    await _load();
    widget.onChanged();
  }

  Future<void> _addPayment() async {
    final liveRemaining = _payments != null
        ? widget.balance.cost -
            _payments!.fold<double>(0, (s, p) => s + p.amount)
        : widget.balance.remaining;

    final result = await showAddPaymentSheet(
      context,
      maxAmount: liveRemaining > 0 ? liveRemaining : 0,
      childName: widget.balance.childName,
    );

    if (result == null || !mounted) return;

    await Ui.runGuarded(
      _messages,
      () => _repository.addPayment(
        widget.event.id,
        widget.balance.childId,
        result.amount,
        paymentMethod: result.method,
        notes: result.notes,
      ),
      successMessage: AppStrings.paymentSaved,
    );
    if (!mounted) return;
    if (widget.closeOnBook) {
      widget.onChanged();
      Navigator.pop(context);
      return;
    }
    await _load();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final myId = context.read<SessionController>().profile?.id;
    final isAdmin = context.read<SessionController>().isAdmin;

    return PaymentSheetView(
      balance: widget.balance,
      payments: _payments,
      reserved: _reserved,
      loading: _loading,
      error: _error,
      canDelete: (p) => isAdmin || widget.canManage || p.paidBy == myId,
      onAdd: _addPayment,
      onToggleReservation: _toggleReservation,
      onDelete: _delete,
    );
  }
}

/// "Which statuses do you want in the file?" One tick per tab of the event
/// screen, each with its number of children.
class _ExportStatusSheet extends StatefulWidget {
  const _ExportStatusSheet({required this.counts, required this.initial});

  final Map<String, int> counts;
  final String initial;

  @override
  State<_ExportStatusSheet> createState() => _ExportStatusSheetState();
}

class _ExportStatusSheetState extends State<_ExportStatusSheet> {
  late final _selected = <String>{widget.initial};

  @override
  Widget build(BuildContext context) {
    const all = ExcelService.eventTabs;
    final allSelected = _selected.length == all.length;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    AppStrings.exportEventHint,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    allSelected ? _selected.clear() : _selected.addAll(all);
                  }),
                  child: Text(allSelected
                      ? AppStrings.clearSelection
                      : AppStrings.selectAll),
                ),
              ],
            ),
          ),
          for (final tab in all)
            CheckboxListTile(
              dense: true,
              value: _selected.contains(tab),
              onChanged: (v) => setState(() {
                v == true ? _selected.add(tab) : _selected.remove(tab);
              }),
              title: Text(
                tab,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              secondary: Text(
                '${widget.counts[tab] ?? 0}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _selected.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(
                          all.where(_selected.contains).toList(),
                        ),
                icon: const Icon(Icons.ios_share_rounded),
                label:
                    Text('${AppStrings.exportSelected} (${_selected.length})'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
