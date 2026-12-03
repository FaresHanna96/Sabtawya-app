import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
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

/// «الخادم المتابع» on the child's page.
class FollowServantRow extends StatefulWidget {
  const FollowServantRow(
      {super.key, required this.child, required this.onChanged});

  final Child child;
  final VoidCallback onChanged;

  @override
  State<FollowServantRow> createState() => _FollowServantRowState();
}

class _FollowServantRowState extends State<FollowServantRow> {
  late final Future<List<FollowServant>> _servants =
      const FollowRepository().servantsOrNone([widget.child.classId]);

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    return FutureBuilder<List<FollowServant>>(
      future: _servants,
      builder: (context, snapshot) {
        final servants = snapshot.data ?? const <FollowServant>[];
        if (servants.isEmpty) return const SizedBox.shrink();
        final follower = followerOf(widget.child, servants);
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SectionCard(
            title: AppStrings.followServant,
            icon: Icons.diversity_1_rounded,
            trailing: canAssignFollow(session, widget.child.classId)
                ? TextButton(
                    onPressed: () async {
                      if (await changeFollowServant(context,
                          child: widget.child, servants: servants)) {
                        widget.onChanged();
                      }
                    },
                    child: const Text(AppStrings.followChange),
                  )
                : null,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                follower?.name ?? AppStrings.followNone,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Inside «متابعة الفصل»: who follows whom. How many each servant has and how
/// many of those still need a follow-up, each one's list, and an even split of
/// the rest.
class FollowTeamSection extends StatefulWidget {
  const FollowTeamSection({
    super.key,
    required this.classId,
    required this.children,
    required this.onChanged,
    this.toFollow = const {},
  });

  /// Children who were absent and are not followed up yet.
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
        if (servants.isEmpty || widget.children.isEmpty) {
          return const SizedBox.shrink();
        }
        List<Child> of(String scope) => [
              for (final c in widget.children)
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

        // A sub-section of the follow-up row: set in, on its own tint.
        return Container(
          margin: const EdgeInsetsDirectional.only(start: 48, bottom: 10),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          decoration: BoxDecoration(
            color: AppColors.navy.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(AppStrings.followWho,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.muted)),
              for (final s in servants) row(s.name, s.id, of(s.id)),
              if (unassigned.isNotEmpty) ...[
                row(AppStrings.followNone, followUnassignedScope, unassigned,
                    color: AppColors.danger),
                if (canAssign)
                  FilledButton(
                    onPressed: _split,
                    child: const Text(AppStrings.followSplitEvenly),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// One servant's line: name, how many children, how many still to follow up.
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
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: color)),
                    Text(AppStrings.followChildren(children),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              if (children > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (due > 0 ? AppColors.coral : AppColors.success)
                        .withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    due > 0 ? AppStrings.followDue(due) : AppStrings.followAllDone,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.readable(
                          due > 0 ? AppColors.coral : AppColors.success),
                    ),
                  ),
                ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(AppIcons.forward, size: 20, color: AppColors.muted),
              ],
            ],
          ),
        ),
      );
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
                        subtitle: m.byLocation
                            ? null
                            : const Text(AppStrings.followNoPlace),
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
