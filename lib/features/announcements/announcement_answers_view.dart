import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/models/announcement.dart';
import 'answer_tile.dart';

/// The admin's «الردود»: each choice in a block of its own with its count,
/// its share and a chip for each person who chose it; then who has not
/// answered, with a reminder for them while the question is open.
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
    final options = announcement.pollOptions;
    // «تأكيد حضور» keeps its colours and icons.
    final rsvp = options.join('|') == AppStrings.rsvpChoices.join('|');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++)
          _OptionBlock(
            label: options[i],
            names: [
              for (final a in answers)
                if (a.choices.contains(i)) a.fullName,
            ],
            answered: answered,
            icon: rsvp ? rsvpLook(i).$1 : Icons.how_to_vote_rounded,
            color: rsvp ? rsvpLook(i).$2 : AppColors.navy,
          ),
        const SizedBox(height: 6),
        if (waiting.isEmpty)
          const Row(
            children: [
              Icon(Icons.done_all_rounded, size: 20, color: AppColors.success),
              SizedBox(width: 8),
              Text(
                AppStrings.everyoneAnswered,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          )
        else ...[
          Row(
            children: [
              const Icon(Icons.schedule_rounded,
                  size: 20, color: AppColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppStrings.notAnswered(waiting.length),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          PeopleChips(names: waiting, color: AppColors.muted),
          const SizedBox(height: 12),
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

/// One choice: its icon and name, how many and what share chose it, a bar,
/// and those people.
class _OptionBlock extends StatelessWidget {
  const _OptionBlock({
    required this.label,
    required this.names,
    required this.answered,
    required this.icon,
    required this.color,
  });

  final String label;
  final List<String> names;
  final int answered;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final share = answered == 0 ? 0.0 : names.length / answered;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${names.length} • ${(share * 100).round()}%',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 6,
              color: color,
              backgroundColor: color.withValues(alpha: 0.1),
            ),
          ),
          const SizedBox(height: 10),
          if (names.isEmpty)
            const Text(
              AppStrings.nobodyChose,
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            )
          else
            PeopleChips(names: names, color: color),
        ],
      ),
    );
  }
}
