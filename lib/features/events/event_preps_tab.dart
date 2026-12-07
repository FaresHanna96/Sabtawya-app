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
import '../servant_activities/prep_review_sheet.dart';
import 'event_prep_sheets.dart';

enum _PrepFilter { all, pending, commented, accepted }

/// The spiritual preps of an activity (التحضيرات): a servant sees the ones
/// asked of them, أمين الخدمة and the event's leader see all and review.
class EventPrepsTab extends StatefulWidget {
  const EventPrepsTab({
    super.key,
    required this.event,
    required this.myId,
    required this.isAdmin,
    required this.canReview,
    this.repo = const EventHubRepository(),
    this.onChanged,
  });

  final Event event;
  final String myId;

  /// Gives preps out and cancels requests.
  final bool isAdmin;

  /// Reviews them: the admin, or this activity's leader.
  final bool canReview;
  final EventHubRepository repo;
  final VoidCallback? onChanged;

  @override
  State<EventPrepsTab> createState() => EventPrepsTabState();
}

class EventPrepsTabState extends State<EventPrepsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _sectionKey = GlobalKey<AsyncSectionState<List<EventPrep>>>();
  _PrepFilter _filter = _PrepFilter.all;

  /// Waiting for review first, then unanswered, returned, accepted.
  static int _rank(EventPrepStatus s) => switch (s) {
        EventPrepStatus.pending => 0,
        EventPrepStatus.assigned => 1,
        EventPrepStatus.commented => 2,
        EventPrepStatus.accepted => 3,
      };

  Future<List<EventPrep>> _load() async {
    final all = await widget.repo.preps(widget.event.id);
    return [...all]..sort((a, b) => _rank(a.status).compareTo(_rank(b.status)));
  }

  Future<void> reload() async {
    await _sectionKey.currentState?.reload();
    widget.onChanged?.call();
  }

  List<EventPrep> _shown(List<EventPrep> all) => switch (_filter) {
        _PrepFilter.all => all,
        _PrepFilter.pending => [
            for (final p in all)
              if (p.status == EventPrepStatus.pending) p
          ],
        _PrepFilter.commented => [
            for (final p in all)
              if (p.status == EventPrepStatus.commented) p
          ],
        _PrepFilter.accepted => [
            for (final p in all)
              if (p.status == EventPrepStatus.accepted) p
          ],
      };

  Future<void> _review(EventPrep prep, {String? position, bool canSkip = false}) async {
    await showPrepReviewSheet(
      context,
      prep: prep.toLessonPrep(),
      position: position,
      canSkip: canSkip,
      allowShare: false,
      loadEvents: widget.repo.prepEvents,
      onReview: (status, comment) async {
        if (!mounted) return;
        await Ui.runGuarded(
          context,
          () => widget.repo.reviewPrep(id: prep.id, status: status, comment: comment),
        );
        if (mounted) await reload();
      },
    );
  }

  /// Opens the waiting preps one after another, like the lesson-prep run.
  Future<void> _run(List<EventPrep> pending) async {
    for (var i = 0; i < pending.length; i++) {
      if (!mounted) return;
      final result = await showPrepReviewSheet(
        context,
        prep: pending[i].toLessonPrep(),
        position: AppStrings.prepPosition(i + 1, pending.length),
        canSkip: true,
        allowShare: false,
        loadEvents: widget.repo.prepEvents,
        onReview: (status, comment) async {
          if (!mounted) return;
          await Ui.runGuarded(
            context,
            () => widget.repo
                .reviewPrep(id: pending[i].id, status: status, comment: comment),
          );
        },
      );
      if (result == PrepReviewResult.closed) break;
    }
    if (mounted) await reload();
  }

  Future<void> _open(EventPrep prep) async {
    final mine = prep.hasServant(widget.myId);
    if (widget.canReview && prep.status == EventPrepStatus.pending) {
      return _review(prep);
    }
    await showPrepSheet(
      context,
      prep: prep,
      repo: widget.repo,
      canSend: mine && prep.isOpenForServant,
      canCancel: widget.isAdmin,
      onDone: reload,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Stack(children: [
      Positioned.fill(child: _list()),
      if (widget.isAdmin)
        PositionedDirectional(
          end: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'add-prep-${widget.event.id}',
            onPressed: () => showAssignPrepSheet(
              context,
              event: widget.event,
              repo: widget.repo,
              onDone: reload,
            ),
            icon: const Icon(Icons.add),
            label: const Text(AppStrings.prepsAdd),
          ),
        ),
    ]);
  }

  Widget _list() => AsyncSection<List<EventPrep>>(
        key: _sectionKey,
        load: _load,
        builder: (context, preps, _) {
          if (preps.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 60),
              EmptyState(
                icon: Icons.auto_stories_outlined,
                title: AppStrings.prepsEmpty,
                body: AppStrings.prepsEmptyBody,
              ),
            ]);
          }
          final pending = [
            for (final p in preps)
              if (p.status == EventPrepStatus.pending) p
          ];
          final shown = _shown(preps);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              if (widget.canReview) ...[
                SegmentedButton<_PrepFilter>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                        value: _PrepFilter.all, label: Text(AppStrings.all)),
                    ButtonSegment(
                        value: _PrepFilter.pending,
                        label: Text(AppStrings.prepPending)),
                    ButtonSegment(
                        value: _PrepFilter.commented,
                        label: Text(AppStrings.prepCommented)),
                    ButtonSegment(
                        value: _PrepFilter.accepted,
                        label: Text(AppStrings.prepAccepted)),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                ),
                if (pending.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () => _run(pending),
                    child: Text(AppStrings.prepsStartReview(pending.length)),
                  ),
                ],
                const SizedBox(height: 12),
              ],
              for (var i = 0; i < shown.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FadeSlideIn(
                    index: i,
                    child: _PrepCard(
                      prep: shown[i],
                      // A servant sees who else is on a shared prep.
                      showServant:
                          widget.canReview || shown[i].servants.length > 1,
                      onTap: () => _open(shown[i]),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class _PrepCard extends StatelessWidget {
  const _PrepCard({
    required this.prep,
    required this.showServant,
    required this.onTap,
  });

  final EventPrep prep;
  final bool showServant;
  final VoidCallback onTap;

  static String _label(EventPrepStatus s) => switch (s) {
        EventPrepStatus.assigned => AppStrings.prepStatusAssigned,
        EventPrepStatus.pending => AppStrings.prepPending,
        EventPrepStatus.commented => AppStrings.prepCommented,
        EventPrepStatus.accepted => AppStrings.prepAccepted,
      };

  static Color _color(EventPrepStatus s) => switch (s) {
        EventPrepStatus.assigned => AppColors.muted,
        EventPrepStatus.pending => AppColors.gold,
        EventPrepStatus.commented => AppColors.sky,
        EventPrepStatus.accepted => AppColors.success,
      };

  @override
  Widget build(BuildContext context) {
    final due = prep.dueDate;
    final today = AppDateUtils.dateOnly(DateTime.now());
    final open = prep.status == EventPrepStatus.assigned ||
        prep.status == EventPrepStatus.commented;
    final late = due != null && open && due.isBefore(today);
    final color = _color(prep.status);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(prep.title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        if (showServant && prep.servantName.isNotEmpty)
                          Text(prep.servantName,
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                        if (due != null)
                          Text(
                            '• ${AppStrings.prepDueLabel}: ${AppDateUtils.formatDate(due)}',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.muted),
                          ),
                        if (late)
                          const Text(AppStrings.prepOverdue,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.danger)),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsetsDirectional.only(start: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(_label(prep.status),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: color)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
