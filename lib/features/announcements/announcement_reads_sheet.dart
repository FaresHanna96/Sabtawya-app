import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/whatsapp.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../core/widgets/whatsapp_icon.dart';
import '../../data/models/announcement.dart';
import 'announcement_answers_view.dart';
import 'announcement_card.dart';

/// One announcement and who got it: «لسه» (each with a WhatsApp nudge) and
/// «قرأوه» (with when). One with a question opens on «الردود» first. Pops with
/// true when the admin asks to delete it.
class AnnouncementReadsSheet extends StatelessWidget {
  const AnnouncementReadsSheet({
    super.key,
    required this.announcement,
    required this.load,
    this.loadAnswers,
    this.remind,
  });

  final Announcement announcement;
  final Future<List<AnnouncementRead>> Function() load;

  /// Needed only when the announcement has a question.
  final Future<List<AnnouncementAnswer>> Function()? loadAnswers;
  final Future<int> Function()? remind;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, controller) => AsyncSection<
          (List<AnnouncementRead>, List<AnnouncementAnswer>?)>(
        load: () async => (
          await load(),
          announcement.hasPoll ? await loadAnswers?.call() : null,
        ),
        enableRefresh: false,
        builder: (context, data, reload) => DefaultTabController(
          length: data.$2 == null ? 2 : 3,
          child: _Content(
            announcement: announcement,
            reads: data.$1,
            answers: data.$2,
            remind: remind,
            controller: controller,
          ),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.announcement,
    required this.reads,
    required this.controller,
    this.answers,
    this.remind,
  });

  final Announcement announcement;
  final List<AnnouncementRead> reads;
  final List<AnnouncementAnswer>? answers;
  final Future<int> Function()? remind;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final unread = [
      for (final r in reads)
        if (!r.isRead) r,
    ];
    final read = [
      for (final r in reads)
        if (r.isRead) r,
    ];
    final tabs = DefaultTabController.of(context);
    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                announcement.title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            AnnouncementMenu(
              onDelete: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AudienceBadge(announcement: announcement),
        ),
        const SizedBox(height: 6),
        AnnouncementMeta(announcement: announcement),
        const SizedBox(height: 10),
        SelectableText(
          announcement.body,
          style: const TextStyle(fontSize: 14, height: 1.6),
        ),
        const SizedBox(height: 12),
        pillTabs(tabs: [
          if (answers != null)
            Tab(
                text: '${AppStrings.answersTab} '
                    '(${answers!.where((a) => a.answered).length})'),
          Tab(text: '${AppStrings.unreadTab} (${unread.length})'),
          Tab(text: '${AppStrings.readTab} (${read.length})'),
        ]),
        const SizedBox(height: 6),
        // The rows live in this one list, so the sheet drags and scrolls as
        // one.
        AnimatedBuilder(
          animation: tabs,
          builder: (context, _) {
            final first = answers == null ? 0 : 1;
            if (answers != null && tabs.index == 0) {
              return AnnouncementAnswersView(
                announcement: announcement,
                answers: answers!,
                remind: remind ?? () async => 0,
              );
            }
            final showRead = tabs.index == first + 1;
            final rows = showRead ? read : unread;
            if (rows.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  showRead ? AppStrings.nobodyRead : AppStrings.everyoneRead,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted),
                ),
              );
            }
            return Column(
              children: [
                for (final r in rows)
                  _ReadRow(
                    key: ValueKey(r.userId),
                    read: r,
                    title: announcement.title,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ReadRow extends StatelessWidget {
  const _ReadRow({super.key, required this.read, required this.title});

  final AnnouncementRead read;
  final String title;

  Future<void> _remind(String number) async {
    final first = read.fullName.trim().split(RegExp(r'\s+')).first;
    await launchUrl(
      WhatsApp.link(number, AppStrings.announcementReminder(first, title)),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final number = read.isRead ? null : WhatsApp.normalise(read.mobile);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        read.isRead ? Icons.done_all_rounded : Icons.schedule_rounded,
        color: read.isRead ? AppColors.success : AppColors.muted,
      ),
      title: Text(read.fullName),
      subtitle: Text(
        read.isRead
            ? '${AppStrings.readAt} ${AppDateUtils.sinceLabel(read.readAt!)}'
            : AppStrings.notReadYet,
        style: const TextStyle(fontSize: 12),
      ),
      trailing: number == null
          ? null
          : IconButton(
              tooltip: AppStrings.remindOnWhatsApp,
              onPressed: () => _remind(number),
              icon: const WhatsAppIcon(size: 22),
            ),
    );
  }
}
