import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/whatsapp.dart';
import '../../core/widgets/whatsapp_icon.dart';
import 'servant_day_widgets.dart' show servantDayActivities;
import 'servant_year.dart';

extension ServantBadgeLook on ServantBadge {
  String get title => switch (this) {
        ServantBadge.faithful => AppStrings.servantBadgeFaithful,
        ServantBadge.greatPrep => AppStrings.servantBadgeGreatPrep,
        ServantBadge.meeting => AppStrings.servantBadgeMeeting,
        ServantBadge.confession => AppStrings.servantBadgeConfession,
        ServantBadge.visit => AppStrings.servantBadgeVisit,
      };

  String get rule => switch (this) {
        ServantBadge.faithful => AppStrings.servantBadgeFaithfulRule,
        ServantBadge.greatPrep => AppStrings.servantBadgeGreatPrepRule,
        ServantBadge.meeting => AppStrings.servantBadgeMeetingRule,
        ServantBadge.confession => AppStrings.servantBadgeConfessionRule,
        ServantBadge.visit => AppStrings.servantBadgeVisitRule,
      };

  IconData get icon => switch (this) {
        ServantBadge.faithful => Icons.verified_rounded,
        ServantBadge.greatPrep => Icons.workspace_premium_rounded,
        ServantBadge.meeting => Icons.groups_rounded,
        ServantBadge.confession => Icons.favorite_rounded,
        ServantBadge.visit => Icons.volunteer_activism_rounded,
      };

  Color get color => switch (this) {
        ServantBadge.faithful => AppColors.navy,
        ServantBadge.greatPrep => AppColors.gold,
        ServantBadge.meeting => AppColors.olive,
        ServantBadge.confession => AppColors.coral,
        ServantBadge.visit => AppColors.maroon,
      };
}

/// One servant's month, for «تقرير الشهر».
class ServantMonthReport {
  const ServantMonthReport({
    required this.month,
    required this.held,
    required this.counts,
    required this.preps,
  });

  final DateTime month;

  /// Saturdays held that month.
  final int held;

  /// Marks per activity (sunday_school, servant_meeting, visit, confession).
  final Map<String, int> counts;

  /// Saturdays with an accepted (or hand-ticked) prep.
  final int preps;

  static ServantMonthReport of(
    ServantYear year,
    String servantId,
    DateTime month, {
    required int preps,
  }) {
    final days = year.held
        .where((d) => d.year == month.year && d.month == month.month)
        .toList();
    return ServantMonthReport(
      month: DateTime(month.year, month.month),
      held: days.length,
      counts: {
        for (final t in servantDayActivities)
          t: days.where((d) => year.typesOn(servantId, d).contains(t)).length,
      },
      preps: preps,
    );
  }

  /// «تقرير نوفمبر لـ مينا: خدمة 3 من 4 • اجتماع 2 • افتقاد 3 • اعتراف 1 •
  /// تحضير 2», then a kind line.
  String text(String servantName) {
    final first = servantName.trim().split(RegExp(r'\s+')).first;
    final m = AppDateUtils.monthName(month.month);
    final parts = [
      '${AppStrings.chipService} ${counts['sunday_school'] ?? 0} ${AppStrings.ofWord} $held',
      '${AppStrings.chipMeeting} ${counts['servant_meeting'] ?? 0}',
      '${AppStrings.visitShort} ${counts['visit'] ?? 0}',
      '${AppStrings.confessionShort} ${counts['confession'] ?? 0}',
      AppStrings.reportPreps(preps),
    ];
    return '${AppStrings.reportHeader(m, first)}\n'
        '${parts.join(' • ')}\n'
        '${AppStrings.reportThanks}';
  }
}

/// «تقرير الشهر»: this month or last, the text, and where to send it.
Future<void> showServantReportSheet(
  BuildContext context, {
  required String servantName,
  required String? mobile,
  required ServantMonthReport thisMonth,
  required ServantMonthReport lastMonth,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _ReportSheet(
      servantName: servantName,
      mobile: mobile,
      reports: [thisMonth, lastMonth],
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.servantName,
    required this.mobile,
    required this.reports,
  });

  final String servantName;
  final String? mobile;
  final List<ServantMonthReport> reports;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final report = widget.reports[_i];
    final text = report.text(widget.servantName);
    final number = WhatsApp.normalise(widget.mobile);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              AppStrings.monthReportTitle,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              segments: [
                for (final (i, r) in widget.reports.indexed)
                  ButtonSegment(
                    value: i,
                    label: Text(AppDateUtils.monthName(r.month.month)),
                  ),
              ],
              selected: {_i},
              onSelectionChanged: (s) => setState(() => _i = s.first),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                text,
                style: const TextStyle(fontSize: 14, height: 1.7),
              ),
            ),
            const SizedBox(height: 12),
            if (number != null)
              FilledButton.icon(
                onPressed: () => launchUrl(
                  WhatsApp.link(number, text),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const WhatsAppIcon(size: 20),
                label: const Text(AppStrings.sendToServant),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  SharePlus.instance.share(ShareParams(text: text)),
              icon: const Icon(Icons.share_outlined),
              label: const Text(AppStrings.shareReport),
            ),
          ],
        ),
      ),
    );
  }
}
