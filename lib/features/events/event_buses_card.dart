import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import 'responsibility_sheets.dart' show pickServants;

/// «توزيع الأتوبيسات», the bus job opened from «المهام»: the bus setup, and a
/// card to the job itself (its servants, state, checklist). After that sheet
/// the job is read again: gone, the page closes; changed, it follows (who is
/// on it, and so who may edit the buses).
class BusJobScreen extends StatefulWidget {
  const BusJobScreen({
    super.key,
    required this.event,
    required this.job,
    required this.canEditFor,
    required this.openDetails,
    required this.reloadJob,
    this.repo = const EventHubRepository(),
    this.onChanged,
  });

  final Event event;
  final EventResponsibility job;

  /// Whether the person looking may edit the buses, for the job as it is.
  final bool Function(EventResponsibility job) canEditFor;
  final Future<void> Function(EventResponsibility job) openDetails;

  /// The job as it is now; null once it was removed.
  final Future<EventResponsibility?> Function() reloadJob;
  final EventHubRepository repo;
  final VoidCallback? onChanged;

  @override
  State<BusJobScreen> createState() => _BusJobScreenState();
}

class _BusJobScreenState extends State<BusJobScreen> {
  late EventResponsibility _job = widget.job;
  var _cardKey = UniqueKey();

  Future<void> _details() async {
    await widget.openDetails(_job);
    final fresh = await widget.reloadJob();
    if (!mounted) return;
    if (fresh == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _job = fresh;
      _cardKey = UniqueKey();
    });
  }

  @override
  Widget build(BuildContext context) {
    final who = _job.assignees.map((a) => a.name).join('، ');
    return Scaffold(
      appBar: AppBar(title: Text(_job.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            EventBusesCard(
              key: _cardKey,
              eventId: widget.event.id,
              canEdit: widget.canEditFor(_job),
              repo: widget.repo,
              onChanged: widget.onChanged,
            ),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                onTap: _details,
                leading: const Icon(Icons.manage_accounts_rounded,
                    color: AppColors.navy),
                title: const Text(AppStrings.busesJobDetails,
                    style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(who.isEmpty
                    ? AppStrings.busesJobDetailsHint
                    : '$who\n${AppStrings.busesJobDetailsHint}'),
                isThreeLine: who.isNotEmpty,
                trailing: const Icon(Icons.chevron_left_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The bus setup on its own page, opened from the boarding list.
class BusSetupScreen extends StatelessWidget {
  const BusSetupScreen({
    super.key,
    required this.eventId,
    required this.canEdit,
    this.repo = const EventHubRepository(),
  });

  final String eventId;
  final bool canEdit;
  final EventHubRepository repo;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(AppStrings.busesTitle)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              EventBusesCard(eventId: eventId, canEdit: canEdit, repo: repo),
            ],
          ),
        ),
      );
}

/// How many buses, which classes ride each (a whole class on one bus) and
/// who leads each bus. The admin, the trip's leader and the servants on the
/// bus job change it; everyone else sees it.
class EventBusesCard extends StatefulWidget {
  const EventBusesCard({
    super.key,
    required this.eventId,
    required this.canEdit,
    this.repo = const EventHubRepository(),
    this.onChanged,
  });

  final String eventId;
  final bool canEdit;
  final EventHubRepository repo;
  final VoidCallback? onChanged;

  @override
  State<EventBusesCard> createState() => _EventBusesCardState();
}

class _EventBusesCardState extends State<EventBusesCard> {
  EventBusPlan? _plan;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final plan = await widget.repo.buses(widget.eventId);
      if (mounted) setState(() => _plan = plan);
    } catch (_) {
      if (mounted) setState(() => _plan = const EventBusPlan());
    }
  }

  Future<void> _run(Future<void> Function() write) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await Ui.runGuarded(context, write);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      await _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _count(int n) =>
      _run(() => widget.repo.setBusCount(widget.eventId, n));

  Future<void> _leader(EventBus bus) async {
    final picked = await pickServants(
      context,
      title: '${AppStrings.busesPickLeader} — ${AppStrings.busName(bus.number)}',
      hint: AppStrings.busesPickLeaderHint,
      servants: widget.repo.servants(),
      current: {if (bus.leaderId != null) bus.leaderId!},
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    await _run(() => widget.repo.setBusLeader(bus.id, picked.first));
  }

  Future<void> _classes(EventBus bus, EventBusPlan plan) async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ClassPicker(bus: bus, plan: plan),
    );
    if (picked == null || !mounted) return;
    await _run(() => widget.repo.setBusClasses(bus.id, picked));
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: plan == null
            ? const SizedBox(
                height: 48,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _head(plan),
                  ..._warnings(plan),
                  for (final bus in plan.buses) _busTile(bus, plan),
                ],
              ),
      ),
    );
  }

  Widget _head(EventBusPlan plan) {
    final n = plan.buses.length;
    return Row(
      children: [
        const Icon(Icons.directions_bus_rounded, color: AppColors.navy),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(AppStrings.busesTitle,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy)),
        ),
        if (widget.canEdit) ...[
          IconButton(
            tooltip: AppStrings.busesCount,
            onPressed: _busy || n == 0 ? null : () => _count(n - 1),
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
          Text('$n',
              key: const ValueKey('bus-count'),
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          IconButton(
            tooltip: AppStrings.busesCount,
            onPressed: _busy || n >= 50 ? null : () => _count(n + 1),
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ] else
          Text(n == 0 ? '' : AppStrings.busesSummary(n),
              style: const TextStyle(color: AppColors.muted)),
      ],
    );
  }

  List<Widget> _warnings(EventBusPlan plan) {
    if (plan.buses.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(AppStrings.busesNone,
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
        ),
      ];
    }
    final noBus = plan.classes
        .where((c) => c.booked > 0 && plan.busOf(c.id) == null)
        .length;
    final noLeader = plan.buses.where((b) => b.leaderId == null).length;
    return [
      for (final line in [
        if (noBus > 0) AppStrings.busesClassesLeft(noBus),
        if (noLeader > 0) AppStrings.busesLeadersLeft(noLeader),
      ])
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('• $line',
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.gold)),
        ),
    ];
  }

  Widget _busTile(EventBus bus, EventBusPlan plan) {
    final names = [
      for (final c in plan.classes)
        if (bus.classIds.contains(c.id)) c.name
    ];
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.navyTint.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(AppStrings.busName(bus.number),
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy)),
              const Spacer(),
              Text(AppStrings.busesKids(plan.kidsOn(bus)),
                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 6),
          _line(
            icon: Icons.person_rounded,
            text: bus.leaderName ?? AppStrings.busesNoLeader,
            warn: bus.leaderId == null,
            onTap: widget.canEdit && !_busy ? () => _leader(bus) : null,
          ),
          _line(
            icon: Icons.groups_rounded,
            text: names.isEmpty ? AppStrings.busesNoClasses : names.join('، '),
            warn: names.isEmpty,
            onTap: widget.canEdit && !_busy ? () => _classes(bus, plan) : null,
          ),
        ],
      ),
    );
  }

  Widget _line({
    required IconData icon,
    required String text,
    required bool warn,
    VoidCallback? onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Icon(icon, size: 18, color: warn ? AppColors.gold : AppColors.navy),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: warn ? AppColors.gold : null)),
              ),
              if (onTap != null)
                const Icon(Icons.edit_rounded, size: 16, color: AppColors.muted),
            ],
          ),
        ),
      );
}

/// Ticks the classes of one bus; a class on another bus says which.
class _ClassPicker extends StatefulWidget {
  const _ClassPicker({required this.bus, required this.plan});

  final EventBus bus;
  final EventBusPlan plan;

  @override
  State<_ClassPicker> createState() => _ClassPickerState();
}

class _ClassPickerState extends State<_ClassPicker> {
  late final Set<String> _picked = {...widget.bus.classIds};

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Text(
            '${AppStrings.busesPickClasses} — '
            '${AppStrings.busName(widget.bus.number)}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final c in widget.plan.classes)
          Builder(builder: (_) {
            final other = widget.plan.busOf(c.id);
            final elsewhere = other != null && other.id != widget.bus.id;
            return CheckboxListTile(
              value: _picked.contains(c.id),
              onChanged: (v) => setState(
                  () => v == true ? _picked.add(c.id) : _picked.remove(c.id)),
              title: Text(c.name),
              subtitle: Text([
                AppStrings.busesKids(c.booked),
                if (elsewhere) AppStrings.busesOnOther(other.number),
              ].join(' • ')),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            );
          }),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_picked.toList()),
          child: const Text(AppStrings.save),
        ),
      ],
    );
  }
}
