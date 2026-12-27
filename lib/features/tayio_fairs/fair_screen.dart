import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/class_tag.dart';
import '../../core/widgets/keyboard_open.dart';
import '../../core/widgets/search_field.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';
import '../children/child_profile_screen.dart';
import 'child_initial.dart';
import 'child_uses_sheet.dart';
import 'fair_days.dart';
import 'fair_form_screen.dart';
import 'fair_header.dart';
import 'record_spend_sheet.dart';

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

/// One معرض: its day, who came and who didn't, what was spent, and a way
/// to record. No date filter: the طايو shown is earned in the معرض's period.
class FairScreen extends StatefulWidget {
  const FairScreen({
    super.key,
    required this.fairId,
    this.today,
  });

  final String fairId;
  final DateTime? today;

  @override
  State<FairScreen> createState() => _FairScreenState();
}

class _FairScreenState extends State<FairScreen> {
  static const _repo = TayioFairRepository();

  final _section = GlobalKey<AsyncSectionState<_FairData>>();

  /// The classes chosen; empty is all of them.
  Set<String> _classIds = const {};
  _Show _show = _Show.all;
  final _search = TextEditingController();
  String _query = '';

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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

  /// A child who came: their uses here, to change one.
  Future<void> _uses(_FairData data, FairChild c) async {
    await showChildUses(context, data.fair, c, data.spends, today: _today);
    await _reload();
  }

  void _openChild(FairChild c) => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ChildProfileScreen(childId: c.childId),
        ),
      );

  /// «السبت 12 ديسمبر»: when recording opens.
  String _opensOn(TayioFair fair) {
    final day = fair.dayToShow(_today);
    return AppStrings.fairOpensOn('${AppDateUtils.weekdayName(day)} '
        '${day.day} ${AppDateUtils.monthName(day.month)}');
  }

  /// A name tapped before the معرض opens: when it does, and a way to the
  /// child's page.
  void _notYet(TayioFair fair, FairChild c) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.navy,
          duration: const Duration(seconds: 5),
          persist: false,
          actionOverflowThreshold: 1,
          content: Text(_opensOn(fair)),
          action: SnackBarAction(
            label: AppStrings.fairChildPage,
            textColor: const Color(0xFFFFD27A),
            onPressed: () {
              if (mounted) _openChild(c);
            },
          ),
        ),
      );
  }

  Future<void> _manage(String action, TayioFair fair) async {
    switch (action) {
      case 'edit':
        final saved = await Navigator.of(context).push<TayioFair>(
          MaterialPageRoute(
              builder: (_) => FairFormScreen(fair: fair, today: _today)),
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
        // On the Saturday picked: today's again after an early close, or another.
        final day = await pickFairSaturday(context,
            today: _today, year: context.read<SessionController>().currentYear);
        if (day == null || !mounted) return;
        if (await Ui.runGuarded(
            context, () => _repo.reopenFair(fair, day, today: _today))) {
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
        return Scaffold(
          appBar: AppBar(
            title: Text(fair.name),
          ),
          body: RefreshIndicator(
            onRefresh: reload,
            child: _body(context, session, data, status),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, SessionController session, _FairData data,
      FairStatus status) {
    final fair = data.fair;
    // An earlier year's معرض: only who came is known, and nothing changes.
    final thisYear = session.currentYear?.id;
    final past = thisYear != null && fair.yearId != thisYear;
    bool inClasses(String id) => _classIds.isEmpty || _classIds.contains(id);
    final inClass = [
      for (final c in data.children)
        if (inClasses(c.classId)) c,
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
    final classes = <String, String>{
      for (final c in data.children) c.classId: c.className,
    };
    // Whoever will record once it opens is told when that is.
    final records = session.canManageFairs || session.myClasses.isNotEmpty;
    final manages = !past && session.ownsFair(fair.createdBy);
    final showClass = {for (final c in inClass) c.classId}.length > 1;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          sliver: SliverToBoxAdapter(
            child: FairHeader(
              fair: fair,
              today: _today,
              came: came,
              total: past ? null : inClass.length,
              spends: data.spends.length,
              onEdit: manages && status != FairStatus.finished
                  ? () => _manage('edit', fair)
                  : null,
              onClose: manages && status == FairStatus.open
                  ? () => _manage('close', fair)
                  : null,
              onReopen: manages && status == FairStatus.finished
                  ? () => _manage('reopen', fair)
                  : null,
            ),
          ),
        ),
        if (status == FairStatus.upcoming && !past && records)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverToBoxAdapter(child: _OpensNote(_opensOn(fair))),
          ),
        // Stays on screen: finding a child is what this page is for.
        PinnedHeaderSliver(
          child: ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SearchField(
                          controller: _search,
                          hint: AppStrings.fairSearch,
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      if (session.seesAllForFairs && classes.length > 1) ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 118,
                          child: ClassFilterChips(
                            minHeight: 48,
                            showIcon: false,
                            classes: [
                              for (final e in classes.entries)
                                ClassFilterOption(id: e.key, name: e.value),
                            ],
                            selectedIds: _classIds,
                            onChanged: (ids) => setState(() => _classIds = ids),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (!past)
                    HideWithKeyboard(
                        child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: _ShowBar(
                        show: _show,
                        all: inClass.length,
                        came: came,
                        finished: status == FairStatus.finished,
                        onChanged: (s) => setState(() => _show = s),
                      ),
                    )),
                ],
              ),
            ),
          ),
        ),
        if (shown.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(AppStrings.noResults,
                    style: TextStyle(color: AppColors.muted)),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          sliver: SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (context, i) {
              final c = shown[i];
              final mine = !past && session.canRecordFair(c.classId);
              final canRecord = status == FairStatus.open && mine;
              return _ChildRow(
                child: c,
                showClass: showClass,
                finished: status == FairStatus.finished,
                canRecord: canRecord,
                onTap: canRecord
                    ? (c.came
                        ? () => _uses(data, c)
                        : () => _record(fair, child: c))
                    : status == FairStatus.upcoming && mine
                        ? () => _notYet(fair, c)
                        : () => _openChild(c),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Why there is no recording button yet.
class _OpensNote extends StatelessWidget {
  const _OpensNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.goldTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock_rounded,
              size: 20, color: AppColors.goldText),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.goldText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// «الكل / حضروا / لسه» with how many in each; one is always on.
class _ShowBar extends StatelessWidget {
  const _ShowBar({
    required this.show,
    required this.all,
    required this.came,
    required this.finished,
    required this.onChanged,
  });

  final _Show show;
  final int all;
  final int came;
  final bool finished;
  final ValueChanged<_Show> onChanged;

  Widget _part(_Show value, int count, String label, Color color) {
    final on = show == value;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () {
              Haptics.select();
              onChanged(value);
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: on ? Colors.white : color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.10)),
      ),
      child: Row(
        children: [
          _part(_Show.all, all, AppStrings.fairBoxAll, AppColors.navy),
          _part(_Show.came, came, AppStrings.fairBoxCame, AppColors.success),
          _part(
              _Show.notYet,
              all - came,
              finished ? AppStrings.fairBoxDidntCome : AppStrings.fairBoxNotYet,
              AppColors.danger),
        ],
      ),
    );
  }
}

/// A child: who they are, what they earned and used here, and what they have
/// («معاه»). While the معرض is open the row has one button: «استخدم» for a
/// child who hasn't come, «تعديل» (their uses here) for one who has.
/// The width of a row's «معاه» and its button.
const double _side = 86;

class _ChildRow extends StatelessWidget {
  const _ChildRow({
    required this.child,
    required this.showClass,
    required this.finished,
    required this.canRecord,
    required this.onTap,
  });

  final FairChild child;
  final bool showClass;
  final bool finished;
  final bool canRecord;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final earned = child.rangeEarned;
    // One short line under the name: used here, then earned in the period.
    final line = <Widget>[
      if (child.came)
        Text(AppStrings.fairSpent(child.spentHere),
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.success))
      else if (finished)
        const Text(AppStrings.fairDidntCome,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.danger)),
      if (earned != null)
        Text(AppStrings.fairEarnedShort(earned),
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              ChildInitial(name: child.childName, size: 42, came: child.came),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(child.childName,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800)),
                        if (showClass)
                          ClassTag(id: child.classId, name: child.className),
                      ],
                    ),
                    if (line.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Wrap(spacing: 10, runSpacing: 2, children: line),
                    ],
                  ],
                ),
              ),
              if (earned != null || canRecord) ...[
                const SizedBox(width: 8),
                // «معاه» over the button, one narrow column, so the name keeps
                // its room; it shrinks on a narrow phone or with large text.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _side),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (earned != null) _Balance(child.available),
                        if (earned != null && canRecord)
                          const SizedBox(height: 6),
                        if (canRecord)
                          child.came ? _EditButton(onTap) : _UseButton(onTap),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// «معاه» over the number, in a small gold box.
class _Balance extends StatelessWidget {
  const _Balance(this.value);

  final int value;

  @override
  Widget build(BuildContext context) => Container(
        width: _side,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.goldTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(AppStrings.fairHas,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.goldText)),
            Text('$value',
                style: const TextStyle(
                    fontSize: 17,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.goldText)),
          ],
        ),
      );
}

class _UseButton extends StatelessWidget {
  const _UseButton(this.onPressed);

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        // The theme stretches buttons to the full width.
        style: FilledButton.styleFrom(
          minimumSize: const Size(_side, 40),
          maximumSize: const Size(_side, 40),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.navyDark,
        ),
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(AppStrings.fairRecord),
        ),
      );
}

/// A soft navy fill, the same shape as «استخدم»: clearly a button, and
/// quieter than the gold one for a child who hasn't come.
class _EditButton extends StatelessWidget {
  const _EditButton(this.onPressed);

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(_side, 40),
          maximumSize: const Size(_side, 40),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: AppColors.navyTint,
          foregroundColor: AppColors.navy,
          elevation: 0,
          textStyle:
              const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
        ),
        icon: const Icon(Icons.edit_rounded, size: 17),
        label: const FittedBox(
            fit: BoxFit.scaleDown, child: Text(AppStrings.fairEditSpend)),
      );
}
