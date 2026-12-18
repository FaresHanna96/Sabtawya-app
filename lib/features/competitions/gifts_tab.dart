import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/class_group_header.dart';
import '../../core/widgets/gift_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/child.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../state/session_controller.dart';
import 'competition_actions.dart';
import 'ranking_tab.dart';

/// «الهدايا»: who of one مرحلة's levels received its gift. Only a child with a
/// level in the stage gets one.
class GiftsTab extends StatefulWidget {
  const GiftsTab({
    super.key,
    required this.board,
    required this.canClose,
    required this.onRefresh,
  });

  final CompetitionBoard board;

  /// Whether «قفل المرحلة» is offered here (who runs the competitions, this
  /// year).
  final bool canClose;
  final Future<void> Function() onRefresh;

  @override
  State<GiftsTab> createState() => _GiftsTabState();
}

class _GiftsTabState extends State<GiftsTab>
    with AutomaticKeepAliveClientMixin {
  static const _repository = CompetitionRepository();

  /// Chosen here; the latest stage with marks until then.
  String? _chosen;

  /// The stage's marks by child. Null while loading or when they could not be
  /// read; [_failed] tells which.
  Map<String, StageGift>? _gifts;
  String? _giftsOf;
  bool _failed = false;

  GiftFilter _filter = GiftFilter.all;
  Set<String> _classIds = {};

  /// Marks made or taken back here, so a load that began before one does not
  /// bring the old state back.
  int _edits = 0;
  final _saving = <String>{};

  @override
  bool get wantKeepAlive => true;

  CompetitionBoard get _board => widget.board;

  /// The chosen stage while it still exists, else the latest with marks.
  String? get _stageId {
    final stages = _board.stages;
    if (stages.any((s) => s.id == _chosen)) return _chosen;
    final held = stages.where((s) => _board.countedIn(s.id).isNotEmpty);
    return (held.isEmpty ? stages : held).lastOrNull?.id;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(GiftsTab old) {
    super.didUpdateWidget(old);
    if (_stageId != _giftsOf) _load();
  }

  Future<void> _load() async {
    final stageId = _stageId;
    final edits = _edits;
    _giftsOf = stageId;
    if (stageId == null) return;
    try {
      final gifts = await _repository.stageGifts(stageId);
      if (!mounted || edits != _edits || _giftsOf != stageId) return;
      setState(() {
        _gifts = gifts;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || _giftsOf != stageId) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _refresh() async {
    await widget.onRefresh();
    await _load();
  }

  void _choose(String? id) {
    if (id == null || id == _stageId) return;
    setState(() {
      _chosen = id;
      _gifts = null;
      _failed = false;
    });
    _load();
  }

  Future<void> _toggle(BoardChild child, String stageId) async {
    final gifts = _gifts;
    if (gifts == null || _saving.contains(child.id)) return;
    final girl = child.gender == Gender.girl;
    final old = gifts[child.id];
    if (old != null) {
      final sure = await Ui.confirm(
        context,
        title: AppStrings.giftUndoTitle(girl),
        message: '${child.name}\n${AppStrings.giftMarkedBy(
          old.giverName,
          old.givenAt == null ? null : AppDateUtils.formatDate(old.givenAt!),
        )}',
        confirmLabel: AppStrings.giftUndoConfirm(girl),
        destructive: true,
      );
      if (!sure || !mounted) return;
    }
    final name = context.read<SessionController>().displayName;
    void put(StageGift? gift) {
      _edits++;
      final next = {...?_gifts};
      gift == null ? next.remove(child.id) : next[child.id] = gift;
      _gifts = next;
    }

    // Shown at once, put back if it could not be saved.
    setState(() {
      _saving.add(child.id);
      put(old != null
          ? null
          : StageGift(
              giverName: name.isEmpty ? null : name, givenAt: DateTime.now()));
    });
    try {
      old == null
          ? await _repository.markStageGift(child.id, stageId)
          : await _repository.unmarkStageGift(child.id, stageId);
      // Filtered to «لسه», the card just left the list: say where it went.
      if (mounted && old == null && _filter == GiftFilter.notYet) {
        Ui.success(context, AppStrings.giftSaved(child.name, girl));
      }
    } catch (e) {
      if (!mounted) return;
      if (_giftsOf == stageId) setState(() => put(old));
      Ui.error(context, e);
    } finally {
      _saving.remove(child.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final stageId = _stageId;
    if (stageId == null) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: const NoMarksYet(title: AppStrings.competitionGiftsNoStages),
      );
    }
    final held = _board.countedIn(stageId).isNotEmpty;
    final stage = _board.stages.firstWhere((s) => s.id == stageId);
    final classes = {for (final c in _board.children) c.classId: c.className};
    final classIds = _classIds.intersection(classes.keys.toSet());

    // Who has a level in the stage, in class order and then by name.
    final levelOf = {
      for (final r in _board.ranking(stageId: stageId, classIds: classIds))
        if ((r.score.level ?? CompetitionLevel.none) != CompetitionLevel.none)
          r.child.id: r.score.level!,
    };
    final winners = [
      for (final c in _board.children)
        if (levelOf.containsKey(c.id)) c,
    ];
    final gifts = _gifts;
    final received =
        gifts == null ? 0 : winners.where((c) => gifts.containsKey(c.id)).length;
    final shown = gifts == null || _filter == GiftFilter.all
        ? winners
        : [
            for (final c in winners)
              if (gifts.containsKey(c.id) == (_filter == GiftFilter.received))
                c,
          ];

    final Widget body;
    if (!held) {
      body = const NoMarksYet(
          title: AppStrings.noScoresYet, body: AppStrings.competitionGiftsWho);
    } else if (!stage.isClosed) {
      body = _StageOpen(
        canClose: widget.canClose,
        onClose: () => setStageClosed(context, stage, closed: true),
      );
    } else if (winners.isEmpty) {
      body = const NoMarksYet(
          title: AppStrings.competitionGiftsNoLevel,
          body: AppStrings.competitionGiftsWho);
    } else if (gifts == null) {
      body = _failed
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 60),
                EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: AppStrings.couldNotLoad,
                ),
              ],
            )
          : const Center(child: CircularProgressIndicator());
    } else if (shown.isEmpty) {
      body = NoMarksYet(
        title: _filter == GiftFilter.notYet
            ? AppStrings.giftNoneLeft
            : AppStrings.giftNoneReceived,
      );
    } else {
      body = _list(shown, levelOf, classes, stageId);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: StageBar(
            board: _board,
            chosen: stageId,
            onChoose: _choose,
            showAll: false,
          ),
        ),
        if (classes.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ClassFilterChips(
              classes: [
                for (final c in classes.entries)
                  ClassFilterOption(id: c.key, name: c.value),
              ],
              selectedIds: classIds,
              onChanged: (ids) => setState(() => _classIds = ids),
            ),
          ),
        if (held && stage.isClosed && winners.isNotEmpty && gifts != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: GiftFilterBar(
              selected: _filter,
              all: winners.length,
              received: received,
              onChanged: (f) => setState(() => _filter = f),
            ),
          ),
        if (held && stage.isClosed && winners.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              AppStrings.competitionGiftsWho,
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ),
        Expanded(
          child: RefreshIndicator(onRefresh: _refresh, child: body),
        ),
      ],
    );
  }

  /// By class when there are several, each child with their level and gift.
  Widget _list(List<BoardChild> shown, Map<String, CompetitionLevel> levelOf,
      Map<String, String> classes, String stageId) {
    final session = context.read<SessionController>();
    final gifts = _gifts!;
    final groups =
        groupByClass(shown, (c) => c.classId, classes.keys.toList());
    final items = <Object>[
      for (final (classId, children) in groups) ...[
        if (groups.length > 1) (classId, children.length),
        ...children,
      ],
    ];
    return ListView.separated(
      key: ValueKey((stageId, _filter, _classIds.join())),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) => FadeSlideIn(
        index: i,
        child: switch (items[i]) {
          (final String classId, final int count) => ClassGroupHeader(
              name: classes[classId] ?? '',
              count: count,
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            ),
          final BoardChild child => _GiftRow(
              child: child,
              level: levelOf[child.id]!,
              showClass: groups.length == 1 && classes.length > 1,
              received: gifts.containsKey(child.id),
              onTap: session.canMarkStageGifts(child.classId)
                  ? () => _toggle(child, stageId)
                  : null,
            ),
          _ => const SizedBox.shrink(),
        },
      ),
    );
  }
}

/// A stage still open: its gifts wait for «قفل المرحلة».
class _StageOpen extends StatelessWidget {
  const _StageOpen({required this.canClose, required this.onClose});

  final bool canClose;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
        children: [
          EmptyState(
            icon: Icons.lock_clock_rounded,
            title: AppStrings.competitionGiftsStageOpen,
            body: canClose
                ? AppStrings.competitionGiftsStageOpenBody
                : AppStrings.competitionGiftsStageOpenWait,
          ),
          if (canClose) ...[
            const SizedBox(height: 16),
            Center(
              child: FilledButton.icon(
                onPressed: onClose,
                icon: const Icon(Icons.lock_rounded),
                label: const Text(AppStrings.competitionCloseStage),
              ),
            ),
          ],
        ],
      );
}

/// A child's name, level and class, and the gift button below.
class _GiftRow extends StatelessWidget {
  const _GiftRow({
    required this.child,
    required this.level,
    required this.showClass,
    required this.received,
    required this.onTap,
  });

  final BoardChild child;
  final CompetitionLevel level;
  final bool showClass;
  final bool received;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colour = levelColor(level);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              child.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: colour.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    AppStrings.competitionLevelOf(level.label),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.readable(colour),
                    ),
                  ),
                ),
                if (showClass)
                  Text(
                    child.className,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            GiftButton(
              received: received,
              girl: child.gender == Gender.girl,
              onTap: onTap,
            ),
          ],
        ),
      ),
    );
  }
}
