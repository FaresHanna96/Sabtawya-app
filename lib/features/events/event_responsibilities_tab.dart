import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import 'event_buses_card.dart';
import 'event_look.dart';
import 'responsibility_sheets.dart';

enum _JobFilter { all, mine, open }

/// The jobs of an activity (المسؤوليات): who is on each, where it stands, and
/// a sheet to run it. The admin gives them out; a servant runs their own.
class EventResponsibilitiesTab extends StatefulWidget {
  const EventResponsibilitiesTab({
    super.key,
    required this.event,
    required this.myId,
    required this.isAdmin,
    this.repo = const EventHubRepository(),
    this.onChanged,
  });

  final Event event;
  final String myId;
  final bool isAdmin;
  final EventHubRepository repo;

  /// Runs after any change, so the overview numbers can be read again.
  final VoidCallback? onChanged;

  @override
  State<EventResponsibilitiesTab> createState() =>
      EventResponsibilitiesTabState();
}

class EventResponsibilitiesTabState extends State<EventResponsibilitiesTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _sectionKey = GlobalKey<AsyncSectionState<List<EventResponsibility>>>();
  _JobFilter _filter = _JobFilter.all;

  /// The activity already has its «توزيع الأتوبيسات» job.
  bool _hasBusJob = false;

  Future<List<EventResponsibility>> _load() async {
    final jobs = await widget.repo.responsibilities(widget.event.id);
    _hasBusJob = jobs.any((j) => j.isBusJob);
    return jobs;
  }

  Future<void> reload() async {
    await _sectionKey.currentState?.reload();
    widget.onChanged?.call();
  }

  /// The job as it is now (the sheet shows it again after each change).
  Future<EventResponsibility?> _fresh(String id) async {
    await reload();
    final all = await widget.repo.responsibilities(widget.event.id);
    for (final j in all) {
      if (j.id == id) return j;
    }
    return null;
  }

  List<EventResponsibility> _shown(List<EventResponsibility> all) =>
      switch (_filter) {
        _JobFilter.all => all,
        _JobFilter.mine => [
            for (final j in all)
              if (j.isMine(widget.myId)) j
          ],
        _JobFilter.open => [
            for (final j in all)
              if (!j.isDone) j
          ],
      };

  /// The bus job opens the bus setup; its details are one tap away there.
  Future<void> _open(EventResponsibility job) async {
    if (!job.isBusJob) return _sheet(job);
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => BusJobScreen(
        event: widget.event,
        job: job,
        canEditFor: (j) => widget.isAdmin || j.isMine(widget.myId),
        openDetails: _sheet,
        reloadJob: () => _fresh(job.id),
        repo: widget.repo,
        onChanged: widget.onChanged,
      ),
    ));
    if (mounted) await reload();
  }

  Future<void> _sheet(EventResponsibility job) => showResponsibilitySheet(
        context,
        job: job,
        repo: widget.repo,
        canEdit: widget.isAdmin || job.isMine(widget.myId),
        isAdmin: widget.isAdmin,
        refresh: () => _fresh(job.id),
        onChanged: reload,
        canRemove: !(job.isBusKind && widget.event.needsBuses),
        onHandOver: (j) => showHandOverSheet(
          context,
          job: j,
          repo: widget.repo,
          myId: widget.myId,
          onDone: reload,
        ),
      );

  Future<void> _add() => widget.isAdmin
      ? showAssignResponsibilitySheet(context,
          eventId: widget.event.id,
          repo: widget.repo,
          onDone: reload,
          offerBus: !widget.event.needsBuses && !_hasBusJob)
      : showSelfResponsibilitySheet(context,
          eventId: widget.event.id, repo: widget.repo, onDone: reload);

  Future<void> _tick(EventResponsibility job) async {
    final next =
        job.isDone ? ResponsibilityState.todo : ResponsibilityState.done;
    await Ui.runGuarded(context, () => widget.repo.setState(job.id, next));
    if (mounted) await reload();
  }

  final _fabShown = ValueNotifier(true);

  @override
  void dispose() {
    _fabShown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Stack(children: [
      Positioned.fill(
        child: HideOnScroll.listener(visible: _fabShown, child: _list()),
      ),
      PositionedDirectional(
        end: 16,
        bottom: 16,
        child: HideOnScroll(
          visible: _fabShown,
          child: FloatingActionButton.extended(
            heroTag: 'add-job-${widget.event.id}',
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: Text(
                widget.isAdmin ? AppStrings.jobsAdd : AppStrings.jobsAddOwn),
          ),
        ),
      ),
    ]);
  }

  Widget _list() {
    return AsyncSection<List<EventResponsibility>>(
      key: _sectionKey,
      load: _load,
      builder: (context, jobs, _) {
        if (jobs.isEmpty) {
          return ListView(children: const [
            SizedBox(height: 60),
            EmptyState(
              icon: Icons.assignment_outlined,
              title: AppStrings.noJobs,
              body: AppStrings.noJobsBody,
            ),
          ]);
        }
        final shown = _shown(jobs);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
          children: [
            _filters(),
            const SizedBox(height: 12),
            for (var i = 0; i < shown.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FadeSlideIn(
                  index: i,
                  child: _JobCard(
                    job: shown[i],
                    canTick: widget.isAdmin || shown[i].isMine(widget.myId),
                    onTap: () => _open(shown[i]),
                    onTick: () => _tick(shown[i]),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _filters() => FilterChipsRow<_JobFilter>(
        values: _JobFilter.values,
        selected: _filter,
        label: (f) => switch (f) {
          _JobFilter.all => AppStrings.all,
          _JobFilter.mine => AppStrings.jobsMine,
          _JobFilter.open => AppStrings.jobsOpen,
        },
        onSelected: (f) => setState(() => _filter = f),
      );
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.canTick,
    required this.onTap,
    required this.onTick,
  });

  final EventResponsibility job;
  final bool canTick;
  final VoidCallback onTap;
  final VoidCallback onTick;

  @override
  Widget build(BuildContext context) {
    final p = job.progress;
    final names = job.assignees.map((a) => a.name).join('، ');
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: job.isDone
                    ? AppStrings.jobStateTodo
                    : AppStrings.jobStateDone,
                child: InkWell(
                  onTap: canTick ? onTick : null,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: job.isDone ? AppColors.success : null,
                      border: Border.all(
                        color: job.isDone
                            ? AppColors.success
                            : AppColors.muted
                                .withValues(alpha: canTick ? 0.6 : 0.25),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: job.isDone
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        decoration:
                            job.isDone ? TextDecoration.lineThrough : null,
                        color: job.isDone ? AppColors.muted : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (job.unassigned)
                          const Text(AppStrings.jobUnassigned,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.danger))
                        else
                          Text(names,
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                        if (job.dueDate != null)
                          Text(
                            '• ${AppStrings.jobDue(AppDateUtils.formatDate(job.dueDate!))}',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.muted),
                          ),
                        if (p.total > 0)
                          Text('• ✔ ${p.done}/${p.total}',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                        if (job.selfAdded) const _Tag(AppStrings.jobSelfAdded),
                      ],
                    ),
                    if (job.dueDate != null && !job.isDone) ...[
                      const SizedBox(height: 5),
                      DueTag(due: job.dueDate!),
                    ],
                  ],
                ),
              ),
              if (job.state == ResponsibilityState.doing)
                const _StatePill(AppStrings.jobStateDoing),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          color: AppColors.navyTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text,
            style: const TextStyle(fontSize: 10, color: AppColors.muted)),
      );
}

class _StatePill extends StatelessWidget {
  const _StatePill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsetsDirectional.only(start: 8),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.skyTint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.skyText)),
      );
}
