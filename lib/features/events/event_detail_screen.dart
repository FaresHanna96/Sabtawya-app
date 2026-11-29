import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'event_payments_view.dart';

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
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaymentHistorySheet(
        event: widget.event,
        balance: balance,
        onChanged: _reload,
      ),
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
    final result = await showDialog<NewPayment>(
      context: context,
      builder: (_) => AddPaymentDialog(
        maxAmount: owed,
        childName: balance.childName,
      ),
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

    final result = await showDialog<NewPayment>(
      context: context,
      builder: (_) => AddPaymentDialog(
        maxAmount: liveRemaining > 0 ? liveRemaining : 0,
      ),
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
    final balance = widget.balance;

    final maxListHeight = MediaQuery.of(context).size.height * 0.45;
    final effectiveRemaining = _payments != null
        ? balance.cost - _payments!.fold<double>(0, (s, p) => s + p.amount)
        : balance.remaining;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant
                  .withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      balance.childName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${AppStrings.remaining}: ${balance.remaining.toStringAsFixed(0)} ج.م',
                      style: TextStyle(
                        fontSize: 13,
                        color: balance.remaining <= 0
                            ? AppColors.olive
                            : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: effectiveRemaining > 0 ? _addPayment : null,
                icon: const Icon(Icons.add, size: 18),
                label: const Text(AppStrings.addPayment),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        // Reserve now, pay later: only while nothing is paid yet.
        if ((_payments ?? const <EventPayment>[]).isEmpty &&
            balance.totalPaid == 0 &&
            !_loading)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _toggleReservation,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _reserved ? AppColors.danger : AppColors.sky,
                ),
                icon: Icon(
                  _reserved
                      ? Icons.event_busy_outlined
                      : Icons.bookmark_add_outlined,
                  size: 18,
                ),
                label: Text(
                  _reserved
                      ? AppStrings.cancelReservation
                      : AppStrings.reserveWithoutPay,
                ),
              ),
            ),
          ),
        const Divider(height: 1),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxListHeight),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Text(_error!))
                  : _payments == null || _payments!.isEmpty
                      ? const Center(
                          child: EmptyState(
                            icon: Icons.payments_outlined,
                            title: AppStrings.noPayments,
                            body: '',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                          itemCount: _payments!.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 4),
                          itemBuilder: (context, index) {
                            final p = _payments![index];
                            final canDelete = isAdmin || p.paidBy == myId;
                            return ListTile(
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              leading: const Icon(
                                Icons.payments_outlined,
                                color: AppColors.navy,
                                size: 20,
                              ),
                              title: Row(
                                children: [
                                  Text(
                                    '${p.amount.toStringAsFixed(0)} ج.م',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: (p.isTayo
                                              ? AppColors.navy
                                              : AppColors.olive)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      p.isTayo
                                          ? AppStrings.paymentMethodTayo
                                          : AppStrings.paymentMethodCash,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: p.isTayo
                                            ? AppColors.navy
                                            : AppColors.olive,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                AppDateUtils.formatDate(p.paidAt),
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.muted),
                              ),
                              trailing: canDelete
                                  ? IconButton(
                                      tooltip: AppStrings.delete,
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: AppColors.danger,
                                        size: 20,
                                      ),
                                      onPressed: () => _delete(p),
                                    )
                                  : null,
                            );
                          },
                        ),
        ),
        SizedBox(height: MediaQuery.of(context).viewInsets.bottom + 16),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Add payment dialog
// ---------------------------------------------------------------------------

/// What [AddPaymentDialog] returns.
typedef NewPayment = ({double amount, String method, String notes});

/// Asks for a payment's amount, method and optional note.
class AddPaymentDialog extends StatefulWidget {
  const AddPaymentDialog({
    super.key,
    required this.maxAmount,
    this.childName,
  });

  final double maxAmount;

  /// Said under the title when the dialog opens from the list.
  final String? childName;

  @override
  State<AddPaymentDialog> createState() => _AddPaymentDialogState();
}

class _AddPaymentDialogState extends State<AddPaymentDialog> {
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  String _method = 'cash';

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(AppStrings.addPayment),
          if (widget.childName != null)
            Text(
              widget.childName!,
              style: const TextStyle(fontSize: 14, color: AppColors.muted),
            ),
        ],
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amountController,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              decoration: InputDecoration(
                labelText: AppStrings.paymentAmount,
                helperText:
                    '${AppStrings.remaining}: ${widget.maxAmount.toStringAsFixed(0)} ج.م',
              ),
              validator: (v) {
                final n = double.tryParse(v?.trim() ?? '');
                if (n == null) return AppStrings.paymentAmountRequired;
                if (n <= 0) return AppStrings.paymentAmountInvalid;
                if (n > widget.maxAmount) {
                  return AppStrings.paymentAmountExceeds;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                AppStrings.paymentMethodLabel,
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _MethodChip(
                  label: AppStrings.paymentMethodCash,
                  selected: _method == 'cash',
                  onTap: () => setState(() => _method = 'cash'),
                ),
                const SizedBox(width: 8),
                _MethodChip(
                  label: AppStrings.paymentMethodTayo,
                  selected: _method == 'tayo',
                  onTap: () => setState(() => _method = 'tayo'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: AppStrings.paymentNotes,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final amount = double.tryParse(_amountController.text.trim()) ?? 0;
            Navigator.of(context).pop<NewPayment>((
              amount: amount,
              method: _method,
              notes: _notesController.text.trim(),
            ));
          },
          child: const Text(AppStrings.save),
        ),
      ],
    );
  }
}

class _MethodChip extends StatelessWidget {
  const _MethodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.navy;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.2),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : color,
          ),
        ),
      ),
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
