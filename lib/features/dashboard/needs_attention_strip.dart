import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/session_controller.dart';
import '../home/more_counts.dart';
import '../home/more_entries.dart';

/// One number the home asks the admin to act on.
class AttentionItem {
  const AttentionItem(this.count, this.entryId, this.icon, this.label, this.color);

  final MoreCount count;

  /// The المزيد entry whose screen opens on tap.
  final String entryId;
  final IconData icon;
  final String label;
  final Color color;
}

const attentionItems = <AttentionItem>[
  AttentionItem(MoreCount.absence, 'absence', Icons.support_agent_rounded,
      AppStrings.attnAbsence, AppColors.coral),
  AttentionItem(MoreCount.declining, 'declining', Icons.trending_down_rounded,
      AppStrings.attnDeclining, AppColors.gold),
  AttentionItem(MoreCount.missingInfo, 'missingInfo', Icons.rule_rounded,
      AppStrings.attnMissing, AppColors.navy),
  AttentionItem(MoreCount.pendingPreps, 'preps', Icons.fact_check_rounded,
      AppStrings.attnPreps, AppColors.sky),
  AttentionItem(MoreCount.invites, 'servants', Icons.person_add_alt_1_rounded,
      AppStrings.attnInvites, AppColors.olive),
];

/// The follow-up numbers, drawn as tiles like on «متابعة المخدومين».
const _followCounts = {
  MoreCount.absence,
  MoreCount.declining,
  MoreCount.missingInfo,
};

/// «محتاج متابعة» on the admin home: the children to follow as tiles (the same
/// three as «متابعة المخدومين»), then what waits for the admin's own answer
/// (preparations, join requests) as rows. Only numbers above zero, each opening
/// its screen. Nothing at all when there is nothing to do.
class NeedsAttentionStrip extends StatelessWidget {
  const NeedsAttentionStrip({
    super.key,
    required this.counts,
    required this.onOpen,
  });

  final Map<MoreCount, int> counts;
  final void Function(String entryId) onOpen;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final i in attentionItems)
        if ((counts[i.count] ?? 0) > 0) i,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    final tiles = [
      for (final i in shown)
        if (_followCounts.contains(i.count)) i,
    ];
    final rows = [
      for (final i in shown)
        if (!_followCounts.contains(i.count)) i,
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: EdgeInsets.fromLTRB(10, 8, 10, rows.isEmpty ? 10 : 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.notifications_active_rounded,
                    size: 18, color: AppColors.coral),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    AppStrings.needsAttention,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (tiles.isNotEmpty)
              // One height for all: a long label shrinks on a narrow phone.
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (n, i) in tiles.indexed) ...[
                      if (n > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _HomeTile(
                          item: i,
                          count: counts[i.count]!,
                          onTap: () => onOpen(i.entryId),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (tiles.isNotEmpty && rows.isNotEmpty) const SizedBox(height: 2),
            for (final (n, i) in rows.indexed) ...[
              if (n > 0)
                Divider(
                  height: 1,
                  color: AppColors.navy.withValues(alpha: 0.07),
                ),
              _WaitingRow(
                item: i,
                count: counts[i.count]!,
                onTap: () => onOpen(i.entryId),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One follow-up number on the home: the number large, what it counts under
/// it, and an arrow saying it opens.
class _HomeTile extends StatelessWidget {
  const _HomeTile({
    required this.item,
    required this.count,
    required this.onTap,
  });

  final AttentionItem item;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = AppColors.readable(item.color);
    return Semantics(
      button: true,
      label: '${item.label} $count',
      excludeSemantics: true,
      child: Material(
        color: item.color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 6, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 20,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                      ),
                    ),
                    Icon(AppIcons.forward,
                        size: 18, color: fg.withValues(alpha: 0.7)),
                  ],
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Something waiting for the admin's answer: a full-width row with its number.
class _WaitingRow extends StatelessWidget {
  const _WaitingRow({
    required this.item,
    required this.count,
    required this.onTap,
  });

  final AttentionItem item;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = AppColors.readable(item.color);
    return Semantics(
      button: true,
      label: '${item.label} $count',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, end: 6),
            child: Row(
              children: [
                Icon(item.icon, size: 20, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 28),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(
                    color: item.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(AppIcons.forward,
                    size: 18, color: fg.withValues(alpha: 0.7)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The follow-up numbers side by side, as on the class page.
class AttentionTiles extends StatelessWidget {
  const AttentionTiles({super.key, required this.tiles});

  /// What each tile counts, how many, and what a tap opens.
  final List<(AttentionItem, int, VoidCallback)> tiles;

  /// The item of [count] in [attentionItems].
  static AttentionItem of(MoreCount count) =>
      attentionItems.firstWhere((i) => i.count == count);

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (n, (item, count, onTap)) in tiles.indexed) ...[
            if (n > 0) const SizedBox(width: 8),
            Expanded(
              child: _Tile(
                item: item,
                count: count,
                onTap: onTap,
              ),
            ),
          ],
        ],
      );
}

/// One follow-up number: icon, the number large, and what it counts.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.item,
    required this.count,
    required this.onTap,
  });

  final AttentionItem item;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = AppColors.readable(item.color);
    return Semantics(
      button: true,
      label: '${item.label} $count',
      excludeSemantics: true,
      child: Material(
        color: item.color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(item.icon, size: 16, color: fg),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '$count',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 19,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Loads the same numbers as the badges on المزيد and shows the strip; loads
/// again when [reloadToken] changes. Quiet while loading or when it fails.
class NeedsAttentionSection extends StatefulWidget {
  const NeedsAttentionSection({
    super.key,
    this.reloadToken = 0,
    this.load,
  });

  final int reloadToken;

  /// Tests give their own numbers.
  final Future<Map<MoreCount, int>> Function()? load;

  @override
  State<NeedsAttentionSection> createState() => _NeedsAttentionSectionState();
}

class _NeedsAttentionSectionState extends State<NeedsAttentionSection> {
  Future<Map<MoreCount, int>>? _future;

  Future<Map<MoreCount, int>> _fetch() {
    if (widget.load != null) return widget.load!();
    final session = context.read<SessionController>();
    return MoreCounts.load(
      yearId: session.currentYear?.id,
      isAdmin: session.isAdmin,
      userId: session.profile?.id,
      classIds: session.homeClassScope,
    );
  }

  @override
  void didUpdateWidget(NeedsAttentionSection old) {
    super.didUpdateWidget(old);
    if (old.reloadToken != widget.reloadToken) _future = _fetch();
  }

  void _open(String id) {
    for (final e in MoreCatalog.all) {
      if (e.id != id || e.open == null) continue;
      Navigator.of(context)
          .push<void>(MaterialPageRoute<void>(builder: (_) => e.open!()))
          .then((_) {
        if (mounted) setState(() => _future = _fetch());
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<MoreCount, int>>(
      future: _future ??= _fetch(),
      builder: (context, snapshot) => NeedsAttentionStrip(
        counts: snapshot.data ?? const {},
        onOpen: _open,
      ),
    );
  }
}
