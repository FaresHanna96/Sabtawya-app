import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/models/child.dart';
import '../../data/repositories/follow_repository.dart';
import '../../state/session_controller.dart';
import 'absence_followup_screen.dart';

/// The list filter for children nobody follows. A servant's list is filtered
/// by their id, the whole class by null.
const followUnassignedScope = '';

/// Who follows [child]: only a servant still serving the child's class.
FollowServant? followerOf(Child? child, List<FollowServant> servants) {
  for (final s in servants) {
    if (s.id == child?.followServantId && s.classId == child?.classId) return s;
  }
  return null;
}

bool inFollowScope(Child? child, List<FollowServant> servants, String? scope) {
  if (scope == null) return true;
  final follower = followerOf(child, servants);
  return scope == followUnassignedScope
      ? follower == null
      : follower?.id == scope;
}

/// Only the class's own servants and the admin split children (the database
/// enforces the same).
bool canAssignFollow(SessionController session, String classId) =>
    session.isAdmin || session.serves(classId);

/// The children this week's split is about: the absentees still to follow up,
/// and whoever a servant already took this week (they stay on that servant's
/// line once called, as done).
List<Child> weekFollowChildren(
  List<Child> children,
  List<FollowServant> servants,
  Set<String> toFollow,
) =>
    [
      for (final c in children)
        if (toFollow.contains(c.id) || followerOf(c, servants) != null) c,
    ];

/// One chip of the list filter.
typedef FollowChip = ({String? scope, String label, int count});

/// «الفصل كله», then my own list, each other servant's and the unassigned.
/// [children] holds one entry per child on the screen.
List<FollowChip> followChips({
  required List<FollowServant> servants,
  required Iterable<Child?> children,
  required String? me,
}) {
  final list = children.toList();
  int count(String? scope) =>
      list.where((c) => inFollowScope(c, servants, scope)).length;
  final names = {for (final s in servants) s.id: s.name};
  final ids = [
    if (names.containsKey(me)) me!,
    for (final id in names.keys)
      if (id != me) id,
  ];
  return [
    (scope: null, label: AppStrings.followAll, count: list.length),
    for (final id in ids)
      (
        scope: id,
        label: id == me ? AppStrings.followMine : names[id]!,
        count: count(id),
      ),
    if (count(followUnassignedScope) > 0)
      (
        scope: followUnassignedScope,
        label: AppStrings.followNone,
        count: count(followUnassignedScope),
      ),
  ];
}

class FollowScopeChips extends StatelessWidget {
  const FollowScopeChips({
    super.key,
    required this.chips,
    required this.selected,
    required this.onSelected,
  });

  final List<FollowChip> chips;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(
          children: [
            for (final chip in chips)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text('${chip.label} (${chip.count})'),
                  selected: chip.scope == selected,
                  // The fill already shows which one; no tick pushing text.
                  showCheckmark: false,
                  selectedColor: AppColors.navy,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w800,
                    color:
                        chip.scope == selected ? Colors.white : AppColors.navy,
                  ),
                  onSelected: (_) => onSelected(chip.scope),
                ),
              ),
          ],
        ),
      );
}

/// Asks who should follow [childName]. Null when closed without a choice;
/// a record holding null means «من غير خادم».
Future<({String? id})?> pickFollowServant(
  BuildContext context, {
  required String childName,
  required List<FollowServant> servants,
  String? current,
  String? me,
}) =>
    showModalBottomSheet<({String? id})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        Widget option(String? id, String label) => ListTile(
              title: Text(label,
                  style:
                      TextStyle(color: id == null ? AppColors.danger : null)),
              trailing: id == current
                  ? const Icon(Icons.check_rounded, color: AppColors.success)
                  : null,
              onTap: () => Navigator.of(sheet).pop((id: id)),
            );
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  '${AppStrings.followPick} • $childName',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              for (final s in servants)
                option(
                    s.id,
                    s.id == me
                        ? '${s.name} (${AppStrings.followYou})'
                        : s.name),
              option(null, AppStrings.followNone),
            ],
          ),
        );
      },
    );

/// Picks and saves; true when something was saved.
Future<bool> changeFollowServant(
  BuildContext context, {
  required Child child,
  required List<FollowServant> servants,
}) async {
  final choice = await pickFollowServant(
    context,
    childName: child.fullName,
    servants: [
      for (final s in servants)
        if (s.classId == child.classId) s,
    ],
    current: followerOf(child, servants)?.id,
    me: context.read<SessionController>().profile?.id,
  );
  if (choice == null || !context.mounted) return false;
  return Ui.runGuarded(
    context,
    () => const FollowRepository().assign([child.id], choice.id),
    successMessage: AppStrings.saved,
  );
}

/// Inside «متابعة الفصل»: this week's split. How many absentees each servant
/// took and how many of those still need a follow-up, each one's list, and an
/// even split of the absentees nobody took. The split starts over every
/// Saturday (the server clears it).
class FollowTeamSection extends StatefulWidget {
  const FollowTeamSection({
    super.key,
    required this.classId,
    required this.children,
    required this.onChanged,
    this.toFollow = const {},
  });

  /// Children who were absent and are not followed up yet: the ones the
  /// split gives out.
  final Set<String> toFollow;

  final String classId;

  /// The class's active children.
  final List<Child> children;
  final VoidCallback onChanged;

  @override
  State<FollowTeamSection> createState() => _FollowTeamSectionState();
}

class _FollowTeamSectionState extends State<FollowTeamSection> {
  late final Future<List<FollowServant>> _servants =
      const FollowRepository().servantsOrNone([widget.classId]);

  Future<void> _split() async {
    const repo = FollowRepository();
    var moves = const <FollowMove>[];
    final read = await Ui.runGuarded(context, () async {
      moves = await repo.previewSplit(widget.classId);
    });
    if (!read || moves.isEmpty || !mounted) return;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => FollowSplitPreview(moves: moves),
    );
    if (confirmed != true || !mounted) return;
    final byServant = <String, List<String>>{};
    for (final m in moves) {
      (byServant[m.servantId] ??= []).add(m.childId);
    }
    final saved = await Ui.runGuarded(
      context,
      () async {
        for (final e in byServant.entries) {
          await repo.assign(e.value, e.key);
        }
      },
      successMessage: AppStrings.saved,
    );
    if (saved) widget.onChanged();
  }

  /// One servant's children, on the follow-up screen.
  Future<void> _openList(String scope) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AbsenceFollowUpScreen(
          initialClassIds: {widget.classId},
          initialScope: scope,
        ),
      ),
    );
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final canAssign = canAssignFollow(session, widget.classId);
    return FutureBuilder<List<FollowServant>>(
      future: _servants,
      builder: (context, snapshot) {
        final servants = snapshot.data ?? const <FollowServant>[];
        final week = weekFollowChildren(
            widget.children, servants, widget.toFollow);
        if (servants.isEmpty || week.isEmpty) {
          return const SizedBox.shrink();
        }
        List<Child> of(String scope) => [
              for (final c in week)
                if (inFollowScope(c, servants, scope)) c,
            ];
        final unassigned = of(followUnassignedScope);

        Widget row(String label, String scope, List<Child> list,
            {Color? color}) {
          final due = list.where((c) => widget.toFollow.contains(c.id)).length;
          return FollowTeamRow(
            label: label,
            color: color,
            children: list.length,
            due: due,
            onTap: list.isEmpty ? null : () => _openList(scope),
          );
        }

        final total = week.length;
        final done = week.where((c) => !widget.toFollow.contains(c.id)).length;
        return Container(
          margin: const EdgeInsets.only(top: 10, bottom: 4),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          decoration: BoxDecoration(
            color: AppColors.navy.withValues(alpha: 0.035),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.navy.withValues(alpha: 0.07)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FollowTeamHeader(done: done, total: total),
              const SizedBox(height: 6),
              for (final (i, s) in servants.indexed)
                row(s.name, s.id, of(s.id), color: followTeamColor(i)),
              if (unassigned.isNotEmpty) ...[
                row(AppStrings.followNone, followUnassignedScope, unassigned,
                    color: AppColors.danger),
                if (canAssign)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 4),
                    child: FilledButton.icon(
                      onPressed: _split,
                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                      label: Text(
                          AppStrings.followSplitCount(unassigned.length)),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(42),
                        backgroundColor: AppColors.coral,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// A servant's own colour in «توزيع الافتقاد» (their initial's circle).
Color followTeamColor(int index) => const [
      AppColors.navy,
      AppColors.olive,
      AppColors.sky,
      AppColors.gold,
    ][index % 4];

/// «توزيع الافتقاد»: what it is, that it starts over every Saturday, and how
/// much of this week's is done.
class FollowTeamHeader extends StatelessWidget {
  const FollowTeamHeader({super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final all = total > 0 && done >= total;
    final tone = all ? AppColors.success : AppColors.coral;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.diversity_3_rounded,
                size: 18, color: AppColors.navy),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                AppStrings.followWho,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              AppStrings.followProgress(done, total),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.readable(tone),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : done / total,
            minHeight: 6,
            color: tone,
            backgroundColor: tone.withValues(alpha: 0.14),
          ),
        ),
        const SizedBox(height: 4),
        const Row(
          children: [
            Icon(Icons.autorenew_rounded, size: 13, color: AppColors.muted),
            SizedBox(width: 4),
            Expanded(
              child: Text(
                AppStrings.followWeekly,
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One servant's line: their initial, name, how many children, and how many
/// of them still need a follow-up («تمام» when none).
class FollowTeamRow extends StatelessWidget {
  const FollowTeamRow({
    super.key,
    required this.label,
    required this.children,
    required this.due,
    this.color,
    this.onTap,
  });

  final String label;
  final int children;
  final int due;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.navy;
    final unassigned = tint == AppColors.danger;
    final idle = children == 0;
    final initial = label.trim().isEmpty ? '?' : label.trim()[0];
    return Opacity(
      opacity: idle ? 0.55 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: unassigned
                      ? Icon(Icons.person_off_rounded,
                          size: 18, color: AppColors.readable(tint))
                      : Text(
                          initial,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.readable(tint),
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: unassigned ? AppColors.readable(tint) : null,
                        ),
                      ),
                      Text(
                        idle
                            ? AppStrings.followNobodyYet
                            : AppStrings.followChildren(children),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                if (!idle)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (due > 0 ? AppColors.coral : AppColors.success)
                          .withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      due > 0
                          ? AppStrings.followDue(due)
                          : '✓ ${AppStrings.followAllDone}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.readable(
                            due > 0 ? AppColors.coral : AppColors.success),
                      ),
                    ),
                  ),
                if (onTap != null) ...[
                  const SizedBox(width: 2),
                  const Icon(AppIcons.forward, size: 20, color: AppColors.muted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What «وزّع بالتساوي» is about to save; pops true to confirm.
class FollowSplitPreview extends StatelessWidget {
  const FollowSplitPreview({super.key, required this.moves});

  final List<FollowMove> moves;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(AppStrings.followSplitPreview,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const Text(AppStrings.followSplitHint,
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final m in moves)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(m.childName),
                        trailing: Text(m.servantName),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text(AppStrings.confirm),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text(AppStrings.cancel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}
