import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/date_picker.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';
import 'fair_form_screen.dart';
import 'fairs_screen.dart';
import 'record_spend_sheet.dart';
import 'spends_sheet.dart';

/// The classes a معرض's lists are asked for: null for every class the reader
/// sees, or a plain servant's own class.
String? fairClassScope(SessionController s) {
  if (s.seesAllForFairs) return null;
  final mine = s.myClasses;
  return mine.isEmpty ? null : mine.first.classId;
}

class _FairData {
  const _FairData(this.fair, this.children, this.spends);
  final TayioFair fair;
  final List<FairChild> children;
  final List<FairSpend> spends;
}

enum _Show { all, came, notYet }

/// One معرض: its range, who came and who didn't, what was spent, and a way
/// to record. No date filter: the طايو shown is earned in the معرض's range.
class FairScreen extends StatefulWidget {
  const FairScreen({
    super.key,
    required this.fairId,
    this.initialClassId,
    this.today,
  });

  final String fairId;
  final String? initialClassId;
  final DateTime? today;

  @override
  State<FairScreen> createState() => _FairScreenState();
}

class _FairScreenState extends State<FairScreen> {
  static const _repo = TayioFairRepository();

  final _section = GlobalKey<AsyncSectionState<_FairData>>();
  late String? _classId = widget.initialClassId;
  _Show _show = _Show.all;
  String _query = '';

  DateTime get _today => widget.today ?? DateTime.now();

  Future<_FairData> _load() async {
    final scope = fairClassScope(context.read<SessionController>());
    final (fair, kids, spends) = await (
      _repo.fair(widget.fairId),
      _repo.fairChildren(widget.fairId, classId: scope),
      _repo.spends(widget.fairId),
    ).wait;
    return _FairData(fair, kids, spends);
  }

  Future<void> _reload() async => _section.currentState?.reload();

  Future<void> _record(TayioFair fair, {FairChild? child}) async {
    await showRecordSpend(context, fair, child: child);
    await _reload();
  }

  Future<void> _undoCame(TayioFair fair, FairChild c) async {
    final yes = await Ui.confirm(context,
        title: AppStrings.fairUndo,
        message: AppStrings.fairUndoCame(c.childName));
    if (!yes || !mounted) return;
    if (await Ui.runGuarded(
        context, () => _repo.unmarkVisit(fair.id, c.childId))) {
      await _reload();
    }
  }

  Future<void> _manage(String action, TayioFair fair) async {
    switch (action) {
      case 'edit':
        final saved = await Navigator.of(context).push<TayioFair>(
          MaterialPageRoute(builder: (_) => FairFormScreen(fair: fair)),
        );
        if (saved != null) await _reload();
      case 'close':
        final yes = await Ui.confirm(context,
            title: AppStrings.fairCloseNow,
            message: AppStrings.fairCloseConfirm);
        if (!yes || !mounted) return;
        if (await Ui.runGuarded(context, () => _repo.closeFair(fair.id))) {
          await _reload();
        }
      case 'reopen':
        DateTime? endsOn;
        final day = DateTime(_today.year, _today.month, _today.day);
        if (day.isAfter(fair.endsOn)) {
          final year = context.read<SessionController>().currentYear;
          final last = year?.endDate ?? day.add(const Duration(days: 365));
          endsOn = await pickDate(
            context: context,
            initialDate:
                last.isAfter(day) ? day.add(const Duration(days: 1)) : day,
            firstDate: day,
            lastDate: last.isAfter(day) ? last : day,
            helpText: AppStrings.fairReopenUntil,
          );
          if (endsOn == null) return;
        }
        if (!mounted) return;
        if (await Ui.runGuarded(
            context, () => _repo.reopenFair(fair.id, endsOn: endsOn))) {
          await _reload();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    return AsyncSection<_FairData>(
      key: _section,
      load: _load,
      builder: (context, data, reload) {
        final fair = data.fair;
        final status = fair.statusOn(_today);
        final canRecord = status == FairStatus.open;
        return Scaffold(
          appBar: AppBar(
            title: Text(fair.name),
          ),
          floatingActionButton: canRecord &&
                  (session.canManageFairs || session.myClasses.isNotEmpty)
              ? FloatingActionButton.extended(
                  onPressed: () => _record(fair),
                  backgroundColor: AppColors.gold,
                  label: const Text(AppStrings.fairRecordSpend),
                )
              : null,
          body: RefreshIndicator(
            onRefresh: reload,
            child: _body(context, session, data, status),
          ),
        );
      },
    );
  }

  Widget _action(
      IconData icon, String label, Color color, VoidCallback onPressed) {
    final fg = AppColors.readable(color);
    return Expanded(
        child: OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 42),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        foregroundColor: fg,
        side: BorderSide(color: fg.withValues(alpha: 0.5)),
      ),
      icon: Icon(icon, size: 18),
      // One line on a narrow phone too.
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    ));
  }

  Widget _body(BuildContext context, SessionController session, _FairData data,
      FairStatus status) {
    final fair = data.fair;
    // An earlier year's معرض: only who came is known, and nothing changes.
    final thisYear = session.currentYear?.id;
    final past = thisYear != null && fair.yearId != thisYear;
    final inClass = [
      for (final c in data.children)
        if (_classId == null || c.classId == _classId) c,
    ];
    final came = inClass.where((c) => c.came).length;
    final q = _query.trim();
    final shown = [
      for (final c in inClass)
        if ((_show == _Show.all || (_show == _Show.came) == c.came) &&
            (q.isEmpty || c.childName.contains(q)))
          c,
    ]..sort((a, b) =>
        (b.rangeEarned ?? b.spentHere).compareTo(a.rangeEarned ?? a.spentHere));
    final spentTotal = data.spends
        .where((s) => _classId == null || s.classId == _classId)
        .fold<int>(0, (sum, s) => sum + s.amount);
    final classes = <String, String>{
      for (final c in data.children) c.classId: c.className,
    };
    final (label, color) = fairStatusLook(status);

    void toggle(_Show s) => setState(() => _show = _show == s ? _Show.all : s);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        Row(
          children: [
            FairStatusPill(label: label, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppStrings.fairRangeLine(AppDateUtils.formatDate(fair.startsOn),
                    AppDateUtils.formatDate(fair.endsOn)),
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ),
          ],
        ),
        if (status == FairStatus.upcoming)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              AppStrings.fairOpensOn(AppDateUtils.formatDate(fair.startsOn)),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        if (!past && session.ownsFair(fair.createdBy)) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if (status == FairStatus.finished)
                _action(Icons.lock_open_rounded, AppStrings.fairReopen,
                    AppColors.success, () => _manage('reopen', fair))
              else ...[
                _action(Icons.edit_rounded, AppStrings.fairEdit,
                    AppColors.navyLight, () => _manage('edit', fair)),
                if (status == FairStatus.open) ...[
                  const SizedBox(width: 8),
                  _action(Icons.lock_rounded, AppStrings.fairCloseNow,
                      AppColors.danger, () => _manage('close', fair)),
                ],
              ],
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (!past)
          Row(
            children: [
              _Box(
                count: inClass.length,
                label: AppStrings.fairBoxAll,
                selected: _show == _Show.all,
                color: AppColors.navyLight,
                onTap: () => setState(() => _show = _Show.all),
              ),
              const SizedBox(width: 8),
              _Box(
                count: came,
                label: AppStrings.fairBoxCame,
                selected: _show == _Show.came,
                color: AppColors.success,
                onTap: () => toggle(_Show.came),
              ),
              const SizedBox(width: 8),
              _Box(
                count: inClass.length - came,
                label: status == FairStatus.finished
                    ? AppStrings.fairBoxDidntCome
                    : AppStrings.fairBoxNotYet,
                selected: _show == _Show.notYet,
                color: AppColors.danger,
                onTap: () => toggle(_Show.notYet),
              ),
            ],
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(AppStrings.fairSpentTotal(spentTotal),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            TextButton(
              onPressed: () async {
                await showSpendsSheet(context, fair, data.spends,
                    today: _today);
                await _reload();
              },
              child: Text(AppStrings.fairSpendLog(data.spends.length)),
            ),
          ],
        ),
        if (session.seesAllForFairs && classes.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text(AppStrings.allClasses),
                  selected: _classId == null,
                  onSelected: (_) => setState(() => _classId = null),
                ),
                for (final e in classes.entries) ...[
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _classId == e.key,
                    onSelected: (_) => setState(() => _classId = e.key),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          decoration: const InputDecoration(
            hintText: AppStrings.fairSearch,
            prefixIcon: Icon(Icons.search_rounded),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 8),
        for (final c in shown)
          _ChildRow(
            child: c,
            status: status,
            canRecord:
                status == FairStatus.open && session.canRecordFair(c.classId),
            onRecord: () => _record(fair, child: c),
            onUndo: status == FairStatus.open &&
                    c.spentHere == 0 &&
                    c.markedBy != null &&
                    (session.canManageFairs ||
                        c.markedBy == session.profile?.id)
                ? () => _undoCame(fair, c)
                : null,
          ),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.count,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final int count;
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: selected ? 0.18 : 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? color : Colors.transparent, width: 1.5),
          ),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 19,
                  color: AppColors.readable(color),
                ),
              ),
              // One line always, so the three boxes stay the same height.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: AppColors.readable(color),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChildRow extends StatelessWidget {
  const _ChildRow({
    required this.child,
    required this.status,
    required this.canRecord,
    required this.onRecord,
    this.onUndo,
  });

  final FairChild child;
  final FairStatus status;
  final bool canRecord;
  final VoidCallback onRecord;

  /// Takes back «حضر بس»; null when the reader may not.
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final Widget trailing;
    if (child.spentHere > 0) {
      trailing = Text(AppStrings.fairSpent(child.spentHere),
          style: const TextStyle(
              color: AppColors.success, fontWeight: FontWeight.w800));
    } else if (child.came) {
      trailing = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(AppStrings.fairCameOnly,
              style: TextStyle(
                  color: AppColors.success, fontWeight: FontWeight.w800)),
          if (onUndo != null)
            TextButton(
              onPressed: onUndo,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 32),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                foregroundColor: AppColors.danger,
              ),
              child: const Text(AppStrings.fairUndo,
                  style: TextStyle(fontSize: 12)),
            ),
        ],
      );
    } else if (canRecord) {
      trailing = OutlinedButton(
          onPressed: onRecord,
          // The theme stretches buttons to the full width.
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 36)),
          child: const Text(AppStrings.fairRecord));
    } else if (status == FairStatus.finished) {
      trailing = const Text(AppStrings.fairDidntCome,
          style: TextStyle(color: AppColors.muted));
    } else {
      trailing = const SizedBox.shrink();
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(child.childName,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    child.rangeEarned == null
                        ? child.className
                        : '${child.className} · '
                            '${AppStrings.fairAvailable(child.available)}',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if (child.rangeEarned != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Column(
                  children: [
                    Text('${child.rangeEarned}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: AppColors.gold)),
                    const Text(AppStrings.fairRangeTayio,
                        style: TextStyle(fontSize: 10, color: AppColors.muted)),
                  ],
                ),
              ),
            trailing,
          ],
        ),
      ),
    );
  }
}
