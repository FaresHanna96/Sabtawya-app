import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../messages/parent_messages_screen.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/utils/message_template.dart';
import '../../core/utils/phone.dart';
import '../../core/utils/whatsapp.dart';
import '../../data/models/child.dart';
import '../../data/models/event.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/event_repository.dart';
import '../../data/services/excel_service.dart';
import '../../data/services/file_service.dart';
import '../../state/session_controller.dart';
import 'add_payment_sheet.dart';
import 'event_payments_view.dart';
import 'payment_sheet_view.dart';

export 'add_payment_sheet.dart' show NewPayment, showAddPaymentSheet;

class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.event});

  final Event event;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  static const _repository = EventRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<List<ChildEventBalance>>>();
  /// What the list is showing.
  final _filter = ValueNotifier<EventFilter>(EventFilter.all);

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  /// Collected so far, by payment method (`cash` / `tayo`).
  Map<String, Map<String, double>> _byChild = const {};

  /// Who to ring for each child: his own number, else his mother's, else his
  /// father's. Children with no number at all are left out.
  Map<String, String> _phones = const {};

  /// The same for WhatsApp, in its international form.
  Map<String, String> _whatsapps = const {};

  /// The children of the list, for messaging their families.
  Map<String, Child> _childrenById = const {};

  /// The balances on screen, for "رسالة للأهالي" on the filter being viewed.
  List<ChildEventBalance> _lastBalances = const [];

  Future<List<ChildEventBalance>> _load() async {
    final balances = await _repository.balances(widget.event.id);
    try {
      final children = await const ChildRepository().all();
      _childrenById = {for (final c in children) c.id: c};
      final phones = <String, String>{};
      for (final c in children) {
        final n = callNumberFor(c);
        if (n != null) phones[c.id] = n;
      }
      _phones = phones;
      _whatsapps = {
        for (final c in children)
          if (WhatsApp.numberFor(c) case final n?) c.id: n,
      };
    } catch (_) {
      // The call and WhatsApp buttons are extras; never block the list.
      _phones = const {};
      _whatsapps = const {};
    }
    try {
      _byChild = await _repository.methodTotalsByChild(widget.event.id);
    } catch (_) {
      _byChild = const {}; // the split is an extra; never block the list
    }
    _lastBalances = balances;
    return balances;
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  bool _exporting = false;

  /// Asks which statuses to include (the filter being viewed is pre-ticked),
  /// then shares an Excel file with one sheet per chosen status.
  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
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
        for (final c in context.read<SessionController>().myClasses)
          c.classId: c.className,
      };
      final bytes = ExcelService.eventWorkbook(
        balances: balances,
        methodByChild: _byChild,
        phones: _phones,
        classNameOf: (id) => names[id] ?? AppStrings.unknown,
        tabs: picked,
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
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _openPayments(ChildEventBalance balance) {
    showChildPaymentSheet(
      context,
      event: widget.event,
      balance: balance,
      onChanged: _reload,
    );
  }

  /// Messages the families of the children on the filter being viewed: a
  /// payment reminder (with what each still owes) where money is owed, an
  /// event reminder for the paid and for those who have not booked.
  Future<void> _message() async {
    final filter = _filter.value;
    final shown = _lastBalances.where(filter.matches).toList();
    final children = [
      for (final b in shown)
        if (_childrenById[b.childId] != null) _childrenById[b.childId]!,
    ];
    final asksMoney =
        filter != EventFilter.paid && filter != EventFilter.notBooked;
    final owes = asksMoney && shown.any((b) => b.remaining > 0);
    final names = {
      for (final c in context.read<SessionController>().myClasses)
        c.classId: c.className,
    };
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ParentMessagesScreen(
          children: children,
          classNames: names,
          eventTitle: widget.event.title,
          remainingByChild: {
            for (final b in shown)
              if (asksMoney && b.remaining > 0) b.childId: b.remaining,
          },
          preferredTemplate:
              owes ? kPaymentReminderTitle : kEventReminderTitle,
        ),
      ),
    );
  }

  /// «دفعة جديدة»: the payment dialog, limited to what is still owed
  /// (read again, in case someone else took money meanwhile).
  Future<void> _pay(ChildEventBalance balance) async {
    var owed = 0.0;
    final read = await Ui.runGuarded(context, () async {
      final paid =
          await _repository.payments(widget.event.id, balance.childId);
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
    return Scaffold(
      appBar: AppBar(
        title: Hero(
          tag: 'event-title-${widget.event.id}',
          child: Material(
            type: MaterialType.transparency,
            child: Text(
              widget.event.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: AppStrings.parentMessages,
            onPressed: _message,
            icon: const Icon(Icons.chat_outlined),
          ),
          IconButton(
            tooltip: AppStrings.exportEvent,
            onPressed: _exporting ? null : _export,
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.ios_share),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(20),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              AppDateUtils.formatDate(widget.event.eventDate),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: AsyncSection<List<ChildEventBalance>>(
          key: _sectionKey,
          load: _load,
          builder: (context, balances, reload) {
            if (balances.isEmpty) {
              return const Center(
                child: EmptyState(
                  icon: Icons.groups_outlined,
                  title: AppStrings.noChildren,
                  body: AppStrings.noChildrenBody,
                ),
              );
            }

            final session = context.read<SessionController>();
            return EventPaymentsView(
              balances: balances,
              filter: _filter,
              classes: [
                for (final c in session.myClasses)
                  (id: c.classId, name: c.className),
              ],
              methodByChild: _byChild,
              phones: _phones,
              whatsapps: _whatsapps,
              onOpen: _openPayments,
              onPay: _pay,
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Payment history bottom sheet
// ---------------------------------------------------------------------------

/// The same sheet the event tab opens for a child: pay, see the payments, or
/// reserve without paying. [onChanged] runs after any change.
Future<void> showChildPaymentSheet(
  BuildContext context, {
  required Event event,
  required ChildEventBalance balance,
  required VoidCallback onChanged,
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
        onChanged: onChanged,
      ),
    );

class _PaymentHistorySheet extends StatefulWidget {
  const _PaymentHistorySheet({
    required this.event,
    required this.balance,
    required this.onChanged,
  });

  final Event event;
  final ChildEventBalance balance;
  final VoidCallback onChanged;

  @override
  State<_PaymentHistorySheet> createState() => _PaymentHistorySheetState();
}

class _PaymentHistorySheetState extends State<_PaymentHistorySheet> {
  static const _repository = EventRepository();

  List<EventPayment>? _payments;
  bool _loading = true;
  String? _error;

  /// Booked without paying; flips locally after reserve / cancel.
  late bool _reserved = widget.balance.reserved;

  Future<void> _toggleReservation() async {
    if (_reserved) {
      final yes = await Ui.confirm(
        context,
        title: AppStrings.cancelReservation,
        message: AppStrings.cancelReservationBody,
        destructive: true,
      );
      if (!yes || !mounted) return;
    }
    final cancel = _reserved;
    final ok = await Ui.runGuarded(
      context,
      () => cancel
          ? _repository.unreserve(widget.event.id, widget.balance.childId)
          : _repository.reserve(widget.event.id, widget.balance.childId),
      successMessage:
          cancel ? AppStrings.reservationCancelled : AppStrings.reservedSaved,
    );
    if (!ok || !mounted) return;
    setState(() => _reserved = !cancel);
    widget.onChanged();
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
      context,
      () => _repository.addPayment(
        widget.event.id,
        widget.balance.childId,
        result.amount,
        paymentMethod: result.method,
        notes: result.notes,
      ),
      successMessage: AppStrings.paymentSaved,
    );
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
      canDelete: (p) => isAdmin || p.paidBy == myId,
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
