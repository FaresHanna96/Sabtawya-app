import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';
import 'fair_form_screen.dart';
import 'fair_screen.dart';

/// What the list needs: the year's معارض, how many came to each, and how
/// many children the reader sees.
class FairsOverview {
  const FairsOverview({
    required this.fairs,
    required this.came,
    required this.total,
    this.past = const [],
  });

  final List<TayioFair> fairs;
  final Map<String, int> came;
  final int total;

  /// Earlier years that had معارض, newest first: the year's name and its
  /// معارض.
  final List<(String, List<TayioFair>)> past;

  static Future<FairsOverview> load(String yearId) async {
    const repo = TayioFairRepository();
    final (all, came, kids, years) = await (
      repo.listFairs(),
      repo.cameCounts(),
      const ChildRepository().all(),
      const AttendanceRepository().years(),
    ).wait;
    List<TayioFair> of(String id) => [
          for (final f in all)
            if (f.yearId == id) f,
        ];
    return FairsOverview(
      fairs: of(yearId),
      came: came,
      total: kids.length,
      past: [
        for (final y in years)
          if (y.id != yearId && of(y.id).isNotEmpty) (y.name, of(y.id)),
      ],
    );
  }
}

/// «معارض الطايو»: open first, then upcoming, then finished. No date filter:
/// each معرض has its own range.
class FairsScreen extends StatefulWidget {
  const FairsScreen({super.key, this.load, this.today});

  /// For tests; the year's معارض otherwise.
  final Future<FairsOverview> Function()? load;
  final DateTime? today;

  @override
  State<FairsScreen> createState() => _FairsScreenState();
}

class _FairsScreenState extends State<FairsScreen> {
  final _section = GlobalKey<AsyncSectionState<FairsOverview>>();

  Future<FairsOverview> _load() {
    if (widget.load != null) return widget.load!();
    final yearId = context.read<SessionController>().currentYear?.id;
    if (yearId == null) {
      return Future.value(const FairsOverview(fairs: [], came: {}, total: 0));
    }
    return FairsOverview.load(yearId);
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<TayioFair>(
      MaterialPageRoute(builder: (_) => const FairFormScreen()),
    );
    if (saved != null) await _section.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final today = widget.today ?? DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.fairsTitle)),
      floatingActionButton: session.canManageFairs
          ? FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add_rounded),
              label: const Text(AppStrings.fairNew),
            )
          : null,
      body: AsyncSection<FairsOverview>(
        key: _section,
        load: _load,
        builder: (context, data, reload) {
          if (data.fairs.isEmpty && data.past.isEmpty) {
            return const EmptyState(
              title: AppStrings.fairsEmpty,
              body: AppStrings.fairsEmptyHint,
              icon: Icons.redeem_rounded,
            );
          }
          final fairs = sortFairs(data.fairs, today);
          Widget row(TayioFair fair, {required int total}) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FairRow(
                  key: ValueKey('fair-${fair.id}'),
                  fair: fair,
                  today: today,
                  came: data.came[fair.id] ?? 0,
                  total: total,
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => FairScreen(fairId: fair.id),
                    ));
                    await reload();
                  },
                ),
              );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              for (final f in fairs) row(f, total: data.total),
              for (final (year, list) in data.past) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Text(year,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: AppColors.muted)),
                ),
                // How many children there were then isn't known.
                for (final f in sortFairs(list, today)) row(f, total: 0),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// One معرض in the list.
class FairRow extends StatelessWidget {
  const FairRow({
    super.key,
    required this.fair,
    required this.today,
    required this.came,
    required this.total,
    required this.onTap,
  });

  final TayioFair fair;
  final DateTime today;
  final int came;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = fair.statusOn(today);
    final (label, color) = fairStatusLook(status);
    final when = switch (status) {
      FairStatus.open => '${AppStrings.fairDaysLeft(fair.daysLeft(today))} · '
          '${AppStrings.fairUntil(AppDateUtils.formatDate(fair.endsOn))}',
      FairStatus.upcoming =>
        AppStrings.fairStartsOn(AppDateUtils.formatDate(fair.startsOn)),
      FairStatus.finished => fairRange(fair),
    };
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: status == FairStatus.open
            ? const BorderSide(color: AppColors.gold, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('🎁', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      fair.name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                  ),
                  FairStatusPill(label: label, color: color),
                ],
              ),
              const SizedBox(height: 6),
              Text(when,
                  style:
                      const TextStyle(fontSize: 12.5, color: AppColors.muted)),
              if (total == 0 && came > 0) ...[
                const SizedBox(height: 8),
                Text(AppStrings.fairCameOnlyCount(came),
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
              ],
              if (status != FairStatus.upcoming && total > 0) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: (came / total).clamp(0, 1).toDouble(),
                          minHeight: 6,
                          color: AppColors.gold,
                          backgroundColor: AppColors.goldTint,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      AppStrings.fairCame(came, total),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// «من ← لحد» for a معرض.
String fairRange(TayioFair f) =>
    '${AppDateUtils.formatDate(f.startsOn)} ← ${AppDateUtils.formatDate(f.endsOn)}';

/// The status words and colour.
(String, Color) fairStatusLook(FairStatus s) => switch (s) {
      FairStatus.open => (AppStrings.fairStatusOpen, AppColors.success),
      FairStatus.upcoming => (AppStrings.fairStatusUpcoming, AppColors.sky),
      FairStatus.finished => (AppStrings.fairStatusFinished, AppColors.muted),
    };

class FairStatusPill extends StatelessWidget {
  const FairStatusPill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.readable(color),
        ),
      ),
    );
  }
}
