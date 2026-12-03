import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/models/announcement.dart';

/// The admin's «الردود»: each choice with its count and names, then who has
/// not answered, with a reminder for them while the question is open.
class AnnouncementAnswersView extends StatelessWidget {
  const AnnouncementAnswersView({
    super.key,
    required this.announcement,
    required this.answers,
    required this.remind,
  });

  final Announcement announcement;
  final List<AnnouncementAnswer> answers;
  final Future<int> Function() remind;

  Future<void> _remind(BuildContext context) async {
    if (!ConnectivityService.instance.isOnline) {
      Ui.info(context, AppStrings.announcementNeedsConnection);
      return;
    }
    var count = 0;
    final ok = await Ui.runGuarded(context, () async {
      count = await remind();
    });
    if (ok && context.mounted) Ui.success(context, AppStrings.reminded(count));
  }

  @override
  Widget build(BuildContext context) {
    final answered = answers.where((a) => a.answered).length;
    final waiting = [
      for (final a in answers)
        if (!a.answered) a.fullName,
    ];
    final closes = announcement.pollClosesAt;
    final closed = closes != null && !closes.isAfter(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < announcement.pollOptions.length; i++)
          _OptionRow(
            label: announcement.pollOptions[i],
            names: [
              for (final a in answers)
                if (a.choices.contains(i)) a.fullName,
            ],
            answered: answered,
          ),
        const Divider(height: 24),
        Text(
          waiting.isEmpty
              ? AppStrings.everyoneAnswered
              : AppStrings.notAnswered(waiting.length),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        if (waiting.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            waiting.join(' • '),
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          if (closed)
            const Text(
              AppStrings.pollClosed,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            )
          else
            OutlinedButton.icon(
              onPressed: () => _remind(context),
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text(AppStrings.remindUnanswered),
            ),
        ],
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.names,
    required this.answered,
  });

  final String label;
  final List<String> names;
  final int answered;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${names.length}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: answered == 0 ? 0 : names.length / answered,
              minHeight: 6,
              color: AppColors.navy,
              backgroundColor: AppColors.navy.withValues(alpha: 0.1),
            ),
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              names.join('، '),
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}
