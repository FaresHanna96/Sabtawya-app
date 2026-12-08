import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import 'responsibility_sheets.dart' show pickServants;

/// «التوزيع»: how many buses, which classes ride each (a whole class on one
/// bus), who leads each bus, and who helps. The admin, the trip's leader and
/// the helpers change the buses; only the admin and the leader pick helpers;
/// everyone else sees what is theirs to see.
class EventBusesCard extends StatefulWidget {
  const EventBusesCard({
    super.key,
    required this.eventId,
    required this.canEdit,
    this.canPickHelpers = false,
    this.repo = const EventHubRepository(),
    this.onChanged,
  });

  final String eventId;
  final bool canEdit;

  /// «بيساعد في التوزيع» can be changed: the admin and the trip's leader.
  final bool canPickHelpers;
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

  Future<void> _helpers(EventBusPlan plan) async {
    final picked = await pickServants(
      context,
      title: AppStrings.busesHelpers,
      hint: AppStrings.busesHelpersHint,
      servants: widget.repo.servants(),
      current: {for (final h in plan.helpers) h.id},
      multiple: true,
    );
    if (picked == null || !mounted) return;
    await _run(() => widget.repo.setBusHelpers(widget.eventId, picked));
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
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: plan == null
            ? const SizedBox(
                height: 48,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _helpersRow(plan),
                  const Divider(height: 20),
                  _countRow(plan),
                  ..._warnings(plan),
                  for (final bus in plan.buses) _busTile(bus, plan),
                ],
              ),
      ),
    );
  }

  /// «عدد الأتوبيسات  [−] n [+]» for whoever edits; «n أتوبيسات» otherwise.
  Widget _countRow(EventBusPlan plan) {
    final n = plan.buses.length;
    return Row(
      children: [
        const Icon(Icons.directions_bus_rounded, color: AppColors.navy),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(AppStrings.busesCount,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy)),
        ),
        if (widget.canEdit)
          Container(
            decoration: BoxDecoration(
              color: AppColors.navyTint,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('bus-remove'),
                  tooltip: AppStrings.busesCount,
                  onPressed: _busy || n == 0 ? null : () => _count(n - 1),
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 28,
                  child: Text('$n',
                      key: const ValueKey('bus-count'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  key: const Key('bus-add'),
                  tooltip: AppStrings.busesCount,
                  onPressed: _busy || n >= 50 ? null : () => _count(n + 1),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          )
        else
          Text(n == 0 ? '' : AppStrings.busesSummary(n),
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: AppColors.muted)),
      ],
    );
  }

  /// No buses yet, or the booked classes on no bus, by name.
  List<Widget> _warnings(EventBusPlan plan) {
    if (plan.buses.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(AppStrings.busesNone,
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
        ),
      ];
    }
    final missing = [
      for (final c in plan.classes)
        if (c.booked > 0 && plan.busOf(c.id) == null) c.name
    ];
    if (missing.isEmpty) return const [];
    return [
      Container(
        key: const Key('buses-missing'),
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.goldTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded,
                size: 18, color: AppColors.goldText),
            const SizedBox(width: 8),
            Expanded(
              child: Text(AppStrings.busesClassesMissing(missing),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldText)),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _busTile(EventBus bus, EventBusPlan plan) {
    final names = [
      for (final c in plan.classes)
        if (bus.classIds.contains(c.id)) c.name
    ];
    final noLeader = bus.leaderId == null;
    final edit = widget.canEdit && !_busy;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: noLeader || names.isEmpty
                ? AppColors.gold.withValues(alpha: 0.5)
                : AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The status drops under the name when the line is too short.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.directions_bus_rounded,
                      size: 18, color: AppColors.navy),
                  const SizedBox(width: 6),
                  Text(AppStrings.busName(bus.number),
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy)),
                  const Text('  ·  ', style: TextStyle(color: AppColors.muted)),
                  Text(AppStrings.busesKids(plan.kidsOn(bus)),
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.muted)),
                ],
              ),
              Wrap(
                key: Key('bus-status-${bus.number}'),
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (!noLeader && names.isNotEmpty)
                    _status(AppStrings.busReady, ok: true),
                  if (noLeader) _status(AppStrings.busNeedsLeader),
                  if (names.isEmpty) _status(AppStrings.busNeedsClasses),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          _field(
            AppStrings.busLeaderLabel,
            noLeader
                ? widget.canEdit
                    ? _addButton(AppStrings.busPickLeader,
                        edit ? () => _leader(bus) : null)
                    : _empty(AppStrings.busNobody)
                : InkWell(
                    onTap: edit ? () => _leader(bus) : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          const Icon(Icons.person_rounded,
                              size: 18, color: AppColors.navy),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(bus.leaderName ?? '',
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700)),
                          ),
                          if (widget.canEdit)
                            const Icon(Icons.chevron_left_rounded,
                                size: 20, color: AppColors.muted),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          _field(
            AppStrings.busClassesLabel,
            names.isEmpty
                ? widget.canEdit
                    ? _addButton(AppStrings.busAddClasses,
                        edit ? () => _classes(bus, plan) : null)
                    : _empty(AppStrings.busNoClassesShort)
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final n in names)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.navyTint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(n,
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy)),
                        ),
                      if (widget.canEdit)
                        TextButton.icon(
                          onPressed: edit ? () => _classes(bus, plan) : null,
                          style: TextButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              visualDensity: VisualDensity.compact),
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text(AppStrings.busEditClasses),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// «جاهز» in green, or what the bus still lacks in gold.
  Widget _status(String text, {bool ok = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: ok ? AppColors.successTint : AppColors.goldTint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ok ? Icons.check_rounded : Icons.error_outline_rounded,
                size: 14, color: ok ? AppColors.success : AppColors.goldText),
            const SizedBox(width: 3),
            Text(text,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: ok ? AppColors.success : AppColors.goldText)),
          ],
        ),
      );

  /// A label on the side, its value or button after it.
  Widget _field(String label, Widget value) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 64,
            child: Text(label,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          ),
          Expanded(child: value),
        ],
      );

  Widget _addButton(String text, VoidCallback? onTap) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 36),
            visualDensity: VisualDensity.compact,
            foregroundColor: AppColors.navy,
            side: BorderSide(color: AppColors.gold.withValues(alpha: 0.8)),
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(text),
        ),
      );

  Widget _empty(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(text,
            style: const TextStyle(fontSize: 13.5, color: AppColors.muted)),
      );

  /// «بيساعد في التوزيع»: their names, and «اختار» for the admin and leader.
  Widget _helpersRow(EventBusPlan plan) {
    final names = plan.helpers.map((h) => h.name).join('، ');
    return Row(
      children: [
        const Icon(Icons.group_add_rounded, size: 20, color: AppColors.navy),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(AppStrings.busesHelpers,
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              Text(names.isEmpty ? AppStrings.busesHelpersNone : names,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
        if (widget.canPickHelpers)
          FilledButton.tonal(
            key: const Key('bus-helpers-pick'),
            onPressed: _busy ? null : () => _helpers(plan),
            style: FilledButton.styleFrom(
                minimumSize: const Size(64, 36),
                visualDensity: VisualDensity.compact),
            child: const Text(AppStrings.busesHelpersPick),
          ),
      ],
    );
  }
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
