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
          if (isAdmin)
            TextButton(
              onPressed: _editRoles,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text(AppStrings.edit),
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
  });

  final List<DutyDay> days;

  /// Null for everyone but the admin.
  final VoidCallback? onFill;
  final void Function(DutyDay day, DutyJob job)? onTapJob;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return ListView(children: const [
        EmptyState(
          icon: Icons.event_busy_outlined,
          title: AppStrings.dutyNoSaturdays,
        ),
      ]);
    }
    final first = days.first;
    final rest = days.skip(1).toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (onFill != null) ...[
          FilledButton.icon(
            onPressed: onFill,
            icon: const Icon(Icons.autorenew_rounded),
            label: const Text(AppStrings.dutyFill),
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
      ],
    );
  }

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
        for (final job in day.jobs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(job.title,
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            subtitle: Text(
              job.servant ?? AppStrings.dutyNobody,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            trailing:
                job.edited ? const Chip(label: Text(AppStrings.dutyEdited)) : null,
            onTap: onTapJob == null ? null : () => onTapJob!(day, job),
          ),
      ],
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
