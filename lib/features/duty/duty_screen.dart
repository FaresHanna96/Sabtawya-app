import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/duty.dart';
import '../../data/models/profile.dart';
import '../../data/repositories/duty_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../state/session_controller.dart';
import 'duty_history_screen.dart';
import 'duty_roles_screen.dart';

const _duty = DutyRepository();

/// «توزيع خدمة السبت»: this Saturday's jobs, and the next four below.
class DutyScreen extends StatefulWidget {
  const DutyScreen({super.key});

  @override
  State<DutyScreen> createState() => _DutyScreenState();
}

class _DutyScreenState extends State<DutyScreen> {
  final _section = GlobalKey<AsyncSectionState<List<DutyDay>>>();

  Future<void> _reload() => _section.currentState?.reload() ?? Future.value();

  Future<void> _editRoles() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const DutyRolesScreen()),
    );
    await _reload();
  }

  Future<void> _fill() async {
    if (!Ui.requireOnline(context)) return;
    final done = await Ui.runGuarded(context, _duty.fill,
        successMessage: AppStrings.dutyFilled);
    if (done) await _reload();
  }

  Future<void> _change(DutyDay day, DutyJob job) async {
    if (!Ui.requireOnline(context)) return;
    List<Profile> servants = const [];
    final loaded = await Ui.runGuarded(context, () async {
      servants =
          await const ServantRepository().servants(includeInactive: false);
    });
    if (!loaded || !mounted) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PickSheet(day: day, job: job, servants: servants),
    );
    if (picked == null || picked == job.servantId || !mounted) return;
    final done = await Ui.runGuarded(
        context, () => _duty.setServant(job.roleId, day.date, picked),
        successMessage: AppStrings.saved);
    if (done) await _reload();
  }

  /// A job with nobody: straight to its servants.
  Future<void> _assign(DutyJob job) async {
    if (!Ui.requireOnline(context)) return;
    List<DutyRole> roles = const [];
    List<Profile> servants = const [];
    final loaded = await Ui.runGuarded(context, () async {
      (roles, servants) = await (
        _duty.roles(),
        const ServantRepository().servants(includeInactive: false),
      ).wait;
    });
    if (!loaded || !mounted) return;
    final role = roles.where((r) => r.id == job.roleId).firstOrNull;
    if (role != null) {
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => DutyRoleScreen(role: role, servants: servants),
      ));
    }
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<SessionController>().isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.dutyTitle),
        actions: [
          IconButton(
            tooltip: AppStrings.dutyHistory,
            icon: const Icon(Icons.history_rounded),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                  builder: (_) => const DutyHistoryScreen()),
            ),
          ),
        ],
      ),
      body: AsyncSection<List<DutyDay>>(
        key: _section,
        load: _duty.board,
        builder: (context, days, _) => DutyBoardView(
          days: days,
          onFill: isAdmin ? _fill : null,
          onTapJob: isAdmin ? _change : null,
          onAssign: isAdmin ? _assign : null,
          onManage: isAdmin ? _editRoles : null,
        ),
      ),
    );
  }
}

/// The board itself, from plain values, so tests need no network.
class DutyBoardView extends StatelessWidget {
  const DutyBoardView({
    super.key,
    required this.days,
    this.onFill,
    this.onTapJob,
    this.onAssign,
    this.onManage,
  });

  final List<DutyDay> days;

  /// Null for everyone but the admin.
  final VoidCallback? onFill;
  final void Function(DutyDay day, DutyJob job)? onTapJob;

  /// Tapping a job with nobody; null for everyone but the admin.
  final void Function(DutyJob job)? onAssign;

  /// Opens the jobs and their servants; null for everyone but the admin.
  final VoidCallback? onManage;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        if (onManage != null) _manage(),
        const EmptyState(
          icon: Icons.event_busy_outlined,
          title: AppStrings.dutyNoSaturdays,
        ),
      ]);
    }
    final first = days.first;
    final rest = days.skip(1).toList();
    final empty = first.jobs.where(_isEmpty).length;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (onManage != null) ...[_manage(), const SizedBox(height: 12)],
        if (onAssign != null && empty > 0) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: _warningBox,
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: _warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(AppStrings.dutyUnassigned(empty),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        SectionCard(
          title: AppStrings.dutyThisSaturday(_short(first.date)),
          child: _day(first),
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: AppStrings.dutyNextSaturdays,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              children: [
                for (final day in rest)
                  if (day.isBreak)
                    ListTile(
                      title: Text(_short(day.date)),
                      subtitle: const Text(AppStrings.dutyBreak),
                    )
                  else
                    ExpansionTile(
                      shape: const Border(),
                      title: Text(_short(day.date)),
                      subtitle: Text(
                        _names(day),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      childrenPadding:
                          const EdgeInsets.symmetric(horizontal: 8),
                      children: [_day(day)],
                    ),
              ],
            ),
          ),
        ],
        if (onFill != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onFill,
            icon: const Icon(Icons.autorenew_rounded),
            label: const Text(AppStrings.dutyFill),
          ),
        ],
      ],
    );
  }

  Widget _manage() => Card(
        margin: EdgeInsets.zero,
        color: AppColors.navy,
        child: ListTile(
          leading: const Icon(Icons.groups_rounded, color: Colors.white),
          title: const Text(AppStrings.dutyManage,
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          subtitle: const Text(AppStrings.dutyManageHint,
              style: TextStyle(color: Colors.white70, fontSize: 12)),
          trailing: const Icon(AppIcons.forward, color: Colors.white),
          onTap: onManage,
        ),
      );

  static const _warning = Color(0xFFB45309);
  static final _warningBox = BoxDecoration(
    color: const Color(0xFFFFF4E0),
    borderRadius: BorderRadius.circular(14),
  );

  static bool _isEmpty(DutyJob job) =>
      job.servantId == null && job.servant == null;

  static String _short(DateTime d) =>
      '${d.day} ${AppDateUtils.monthName(d.month)}';

  static String _names(DutyDay day) {
    final names = [
      for (final j in day.jobs)
        if (j.servant != null) j.servant!,
    ];
    return names.isEmpty ? AppStrings.dutyNotFilled : names.join(' • ');
  }

  Widget _day(DutyDay day) {
    if (day.isBreak) {
      return const Text(AppStrings.dutyBreak,
          style: TextStyle(color: AppColors.muted));
    }
    if (day.jobs.isEmpty) {
      return const Text(AppStrings.dutyNoJobs,
          style: TextStyle(color: AppColors.muted));
    }
    return Column(
      children: [
        for (final job in day.jobs) _jobCard(day, job),
      ],
    );
  }

  Widget _jobCard(DutyDay day, DutyJob job) {
    final empty = _isEmpty(job);
    final assign = empty && onAssign != null;
    final onTap = assign
        ? () => onAssign!(job)
        : onTapJob == null
            ? null
            : () => onTapJob!(day, job);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: assign ? _warningBox.color : const Color(0xFFF4F6FB),
      child: ListTile(
        leading: Icon(
          empty ? Icons.person_add_alt_1_rounded : Icons.assignment_ind_rounded,
          color: assign ? _warning : AppColors.navy,
        ),
        title: Text(job.title,
            style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        subtitle: Text(
          assign
              ? AppStrings.dutyPickServants
              : job.servant ?? AppStrings.dutyNobody,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: assign ? _warning : null,
          ),
        ),
        trailing: job.edited
            ? const Chip(label: Text(AppStrings.dutyEdited))
            : onTap == null
                ? null
                : const Icon(AppIcons.forward),
        onTap: onTap,
      ),
    );
  }
}

/// Who takes this job on this Saturday only.
class _PickSheet extends StatelessWidget {
  const _PickSheet(
      {required this.day, required this.job, required this.servants});

  final DutyDay day;
  final DutyJob job;
  final List<Profile> servants;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${job.title} — ${DutyBoardView._short(day.date)}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(AppStrings.dutyPickHint,
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final s in servants)
                    ListTile(
                      leading: Icon(
                        s.id == job.servantId
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: AppColors.navy,
                      ),
                      title: Text(s.fullName),
                      trailing: s.id == job.turnServantId
                          ? const Text(AppStrings.dutyTheirTurn)
                          : null,
                      onTap: () => Navigator.of(context).pop(s.id),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
