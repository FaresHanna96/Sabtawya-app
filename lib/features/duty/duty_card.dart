import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/duty.dart';
import '../../data/repositories/duty_repository.dart';
import '../../data/supabase/db.dart';
import 'duty_screen.dart';

/// «دورك السبت ده» on the servant home. Nothing at all when they have no job,
/// or the roster cannot be read.
class DutyCardSection extends StatefulWidget {
  const DutyCardSection({super.key, required this.reloadToken});

  final int reloadToken;

  @override
  State<DutyCardSection> createState() => _DutyCardSectionState();
}

class _DutyCardSectionState extends State<DutyCardSection> {
  late Future<DutyDay?> _day = _load();

  Future<DutyDay?> _load() async {
    try {
      final days = await const DutyRepository().board(weeks: 1);
      return days.isEmpty ? null : days.first;
    } catch (_) {
      return null;
    }
  }

  @override
  void didUpdateWidget(DutyCardSection old) {
    super.didUpdateWidget(old);
    if (old.reloadToken != widget.reloadToken) _day = _load();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DutyDay?>(
      future: _day,
      builder: (context, snapshot) {
        final day = snapshot.data;
        if (day == null) return const SizedBox.shrink();
        return DutyCard(
          day: day,
          userId: Db.userId,
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => const DutyScreen()),
          ),
        );
      },
    );
  }
}

class DutyCard extends StatelessWidget {
  const DutyCard({super.key, required this.day, this.userId, this.onTap});

  final DutyDay day;
  final String? userId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final mine = [
      for (final j in day.jobs)
        if (userId != null && j.servantId == userId) j.title,
    ];
    if (mine.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: const Icon(Icons.assignment_ind_rounded,
              color: AppColors.gold),
          title: Text(
            '${AppStrings.dutyYourTurn} • ${day.date.day} '
            '${AppDateUtils.monthName(day.date.month)}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          subtitle: Text(
            mine.join('، '),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          trailing: const Icon(AppIcons.forward, color: AppColors.muted),
          onTap: onTap,
        ),
      ),
    );
  }
}
