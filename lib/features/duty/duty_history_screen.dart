import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/duty.dart';
import '../../data/repositories/duty_repository.dart';

/// Who had each job on every past Saturday, newest first. Read only.
class DutyHistoryScreen extends StatelessWidget {
  const DutyHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.dutyHistory)),
      body: AsyncSection<List<DutyDay>>(
        load: const DutyRepository().history,
        builder: (context, days, _) => DutyHistoryView(days: days),
      ),
    );
  }
}

/// The list itself, from plain values, so tests need no network.
class DutyHistoryView extends StatelessWidget {
  const DutyHistoryView({super.key, required this.days});

  final List<DutyDay> days;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return ListView(children: const [
        EmptyState(
          icon: Icons.event_busy_outlined,
          title: AppStrings.dutyNoHistory,
        ),
      ]);
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      itemCount: days.length,
      itemBuilder: (context, i) {
        final day = days[i];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: PageStorageKey(day.date),
            shape: const Border(),
            initiallyExpanded: i == 0,
            title: Text(
              AppDateUtils.formatDate(day.date),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final job in day.jobs)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(job.title,
                      style: const TextStyle(color: AppColors.muted)),
                  trailing: Text(
                    job.servant ?? AppStrings.dutyNobody,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
