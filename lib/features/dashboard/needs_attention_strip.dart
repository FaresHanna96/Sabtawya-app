import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/session_controller.dart';
import '../home/more_counts.dart';
import '../home/more_entries.dart';

/// One number the home asks the servant to act on.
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

/// «محتاج متابعة» on the home: the children to follow as tiles (the same
/// three as «متابعة المخدومين»), the rest as small chips; only numbers above
/// zero, each opening its screen. Nothing at all when there is nothing to do.
class NeedsAttentionStrip extends StatelessWidget {
  const NeedsAttentionStrip({
    super.key,
    required this.counts,
    required this.onOpen,
    this.compact = false,
  });

  final Map<MoreCount, int> counts;
  final void Function(String entryId) onOpen;

  /// Smaller tiles and chips (admin view).
  final bool compact;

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
    final chips = [
      for (final i in shown)
        if (!_followCounts.contains(i.count)) i,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_rounded,
                  size: 16, color: AppColors.coral),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  AppStrings.needsAttention,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
              if (tiles.isNotEmpty)
                const Flexible(
                  child: Text(
                    AppStrings.attnTapHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted),
                  ),
                ),
            ],
          ),
          if (tiles.isNotEmpty) ...[
            const SizedBox(height: 8),
            AttentionTiles(
              compact: compact,
              tiles: [
                for (final i in tiles)
                  (i, counts[i.count]!, () => onOpen(i.entryId)),
              ],
            ),
          ],
          if (chips.isNotEmpty) ...[
            SizedBox(height: tiles.isEmpty ? 8 : 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final i in chips)
                  _Chip(
                    item: i,
                    count: counts[i.count]!,
                    compact: compact,
                    onTap: () => onOpen(i.entryId),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The follow-up numbers side by side, as on the home and the class page.
class AttentionTiles extends StatelessWidget {
  const AttentionTiles({super.key, required this.tiles, this.compact = false});

  /// What each tile counts, how many, and what a tap opens.
  final List<(AttentionItem, int, VoidCallback)> tiles;
  final bool compact;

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
                compact: compact,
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
    required this.compact,
    required this.onTap,
  });

  final AttentionItem item;
  final int count;
  final bool compact;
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
            padding: EdgeInsets.symmetric(
                horizontal: 8, vertical: compact ? 6 : 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(item.icon, size: compact ? 14 : 16, color: fg),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '$count',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: compact ? 17 : 19,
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
                      fontSize: compact ? 10.5 : 11.5,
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

/// Anything else to act on (preparations, invites): a small chip.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.item,
    required this.count,
    required this.compact,
    required this.onTap,
  });

  final AttentionItem item;
  final int count;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = AppColors.readable(item.color);
    return Material(
      color: item.color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact ? 28 : 34),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.icon, size: compact ? 13 : 15, color: fg),
                SizedBox(width: compact ? 4 : 6),
                Flexible(
                  child: Text(
                    '${item.label} · $count',
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      fontWeight: FontWeight.w800,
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
    this.compact = false,
  });

  final int reloadToken;

  /// Tests give their own numbers.
  final Future<Map<MoreCount, int>> Function()? load;

  /// Smaller chips (admin view).
  final bool compact;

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
        compact: widget.compact,
      ),
    );
  }
}
