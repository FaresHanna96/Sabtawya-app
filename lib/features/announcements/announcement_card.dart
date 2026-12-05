import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/announcement.dart';
import 'audience_selector.dart';

/// One sent announcement in the admin's list: what it says, who it went to,
/// when and by whom, and how far it has been read.
class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({
    super.key,
    required this.announcement,
    required this.onTap,
    required this.onDelete,
  });

  final Announcement announcement;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final a = announcement;
    final progress = a.recipients == 0 ? 0.0 : a.readCount / a.recipients;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      a.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  AnnouncementMenu(onDelete: onDelete),
                ],
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    AudienceBadge(announcement: a),
                    const SizedBox(height: 6),
                    AnnouncementMeta(announcement: a),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 6,
                              color: AppColors.success,
                              backgroundColor:
                                  AppColors.success.withValues(alpha: 0.12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          AppStrings.readOf(a.readCount, a.recipients),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    if (a.hasPoll) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.how_to_vote_rounded,
                              size: 16, color: AppColors.navy),
                          const SizedBox(width: 6),
                          Text(
                            AppStrings.answeredOf(
                                a.answeredCount, a.recipients),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
                          ),
                        ],
                      ),
                      if (a.pollCounts.length == a.pollOptions.length) ...[
                        const SizedBox(height: 6),
                        PollCountsRow(announcement: a),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Each choice of the question with how many chose it, as small chips. The
/// names are in «الردود» when the card is opened.
class PollCountsRow extends StatelessWidget {
  const PollCountsRow({super.key, required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final a = announcement;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < a.pollOptions.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              AppStrings.optionCount(a.pollOptions[i], a.pollCounts[i]),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ),
      ],
    );
  }
}

/// Who it went to, as a tinted label with the audience's icon.
class AudienceBadge extends StatelessWidget {
  const AudienceBadge({super.key, required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(audienceIcon(announcement.audience),
              size: 16, color: AppColors.navy),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              announcement.audienceLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// When it was sent and by whom.
class AnnouncementMeta extends StatelessWidget {
  const AnnouncementMeta({super.key, required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final sender = announcement.senderName;
    return Text(
      [
        AppDateUtils.sinceLabel(announcement.createdAt),
        if (sender != null) sender,
      ].join(' • '),
      style: const TextStyle(fontSize: 12, color: AppColors.muted),
    );
  }
}

/// The ⋮ of an announcement. Deleting is confirmed by the caller.
class AnnouncementMenu extends StatelessWidget {
  const AnnouncementMenu({super.key, required this.onDelete});

  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<bool>(
      tooltip: AppStrings.announcementOptions,
      icon: const Icon(Icons.more_vert, color: AppColors.muted),
      // Runs after the menu has closed, so the caller may pop or open a dialog.
      onSelected: (_) => onDelete(),
      itemBuilder: (_) => const [
        PopupMenuItem<bool>(
          value: true,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 20, color: AppColors.danger),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  AppStrings.deleteAnnouncement,
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
