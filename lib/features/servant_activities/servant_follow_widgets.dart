import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/whatsapp_icon.dart';
import '../../data/models/servant_activity.dart';
import 'prep_review_sheet.dart';
import 'servant_badges.dart';
import 'servant_day_widgets.dart' show ActivityDayTag;
import 'servant_year.dart';

// The admin's page of one servant: each fact once. The year's numbers, one
// line per Saturday, and the badges.

/// «تحضير مستني مراجعة — راجعها»: on top of the page, only while a prep waits.
class PrepWaitingStrip extends StatelessWidget {
  const PrepWaitingStrip({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.goldTint,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.hourglass_top_rounded,
                  size: 20, color: AppColors.warningText),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppStrings.prepsWaitingReview(count),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warningText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                AppStrings.prepsReview,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.warningText,
                ),
              ),
              const Icon(AppIcons.forward,
                  size: 18, color: AppColors.warningText),
            ],
          ),
        ),
      ),
    );
  }
}

/// «السنة دي»: how many Saturdays the servant did each activity, as a bar and
/// «5 من 11», then the month's report to send.
class ServantYearCard extends StatelessWidget {
  const ServantYearCard({
    super.key,
    required this.sundaySchool,
    required this.servantMeeting,
    required this.visit,
    required this.confession,
    required this.preps,
    required this.heldSessions,
    required this.prepSessions,
    required this.onReport,
  });

  final int sundaySchool;
  final int servantMeeting;
  final int visit;
  final int confession;
  final int preps;

  /// The Saturdays held so far (one per date).
  final int heldSessions;

  /// Of those, the ones a prep is expected for (no نشاط ترفيهي).
  final int prepSessions;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: AppStrings.thisYear,
      trailing: Text(
        AppStrings.outOfSaturdays(heldSessions),
        style: const TextStyle(fontSize: 13, color: AppColors.muted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CountRow(AppIcons.sundaySchool, AppStrings.chipService,
              sundaySchool, heldSessions),
          _CountRow(AppIcons.servantMeeting, AppStrings.servantMeetingShort,
              servantMeeting, heldSessions),
          _CountRow(Icons.assignment_outlined, AppStrings.lessonPrep, preps,
              prepSessions),
          _CountRow(
              AppIcons.visit, AppStrings.visitShort, visit, heldSessions),
          _CountRow(AppIcons.confession, AppStrings.confessionShort,
              confession, heldSessions),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onReport,
            icon: const WhatsAppIcon(size: 20),
            label: const Text(AppStrings.sendMonthReport),
          ),
        ],
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow(this.icon, this.label, this.count, this.of);

  final IconData icon;
  final String label;
  final int count;
  final int of;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.navy),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: Text(
                label,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    // A mark made ahead can take the count past the Saturdays.
                    value: of == 0 ? 0 : (count / of).clamp(0, 1).toDouble(),
                    minHeight: 7,
                    backgroundColor: AppColors.navy.withValues(alpha: 0.10),
                    color: AppColors.navy,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: Text(
                AppStrings.progressOf(count, of),
                textAlign: TextAlign.end,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One Saturday of a servant: what they were marked for, and their prep.
class ServantSaturday {
  const ServantSaturday({
    required this.date,
    required this.marks,
    this.prep,
    this.activity = false,
    this.held = true,
  });

  final DateTime date;

  /// The activity types marked that day, a hand-ticked prep included.
  final Set<String> marks;

  /// The prep they sent; the one still waiting first, when there are several.
  final LessonPrep? prep;

  /// A نشاط ترفيهي: no prep expected.
  final bool activity;

  /// False for a Saturday still to come that already has a prep.
  final bool held;

  static String _key(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// A prep waiting for review outranks one with a comment, then an accepted.
  static int _rank(LessonPrep p) => p.isPending
      ? 0
      : p.isCommented
          ? 1
          : 2;

  /// The [held] Saturdays, and any other day in [preps], latest first.
  static List<ServantSaturday> listOf({
    required Iterable<DateTime> held,
    required Iterable<ServantAttendance> marks,
    required Iterable<LessonPrep> preps,
    Iterable<DateTime> activityDays = const [],
  }) {
    final days = <String, DateTime>{for (final d in held) _key(d): d};
    final heldKeys = days.keys.toSet();
    final prepOf = <String, LessonPrep>{};
    for (final p in preps) {
      final k = _key(p.sessionDate);
      days.putIfAbsent(k, () => p.sessionDate);
      final other = prepOf[k];
      if (other == null || _rank(p) < _rank(other)) prepOf[k] = p;
    }
    final markOf = <String, Set<String>>{};
    for (final m in marks) {
      (markOf[_key(m.date)] ??= {}).add(m.activityType);
    }
    final activity = activityDays.map(_key).toSet();
    return [
      for (final MapEntry(key: k, value: date) in days.entries)
        ServantSaturday(
          date: date,
          marks: markOf[k] ?? const {},
          prep: prepOf[k],
          activity: activity.contains(k),
          held: heldKeys.contains(k),
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }
}

/// «كل سبت»: one line per Saturday and a column per activity, so a gap shows
/// by looking down its column. A prep opens from its own cell.
class ServantSaturdaysCard extends StatefulWidget {
  const ServantSaturdaysCard({
    super.key,
    required this.saturdays,
    required this.onOpenPrep,
  });

  /// Latest first.
  final List<ServantSaturday> saturdays;
  final ValueChanged<LessonPrep> onOpenPrep;

  static const firstShown = 5;

  @override
  State<ServantSaturdaysCard> createState() => _ServantSaturdaysCardState();
}

class _ServantSaturdaysCardState extends State<ServantSaturdaysCard> {
  static const _columns = [
    ('sunday_school', AppStrings.chipService),
    ('servant_meeting', AppStrings.chipMeeting),
    ('visit', AppStrings.visitShort),
    ('confession', AppStrings.confessionShort),
  ];

  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.saturdays;
    const first = ServantSaturdaysCard.firstShown;
    final shown = _all ? all : all.take(first).toList();
    return SectionCard(
      title: AppStrings.everySaturday,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: all.isEmpty
          ? const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                AppStrings.noAttendanceRecords,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Each mark below says its column to a screen reader.
                ExcludeSemantics(
                  child: _line(
                    const SizedBox.shrink(),
                    [
                      for (final (_, label) in _columns) _head(label),
                      _head(AppStrings.chipPrep),
                    ],
                  ),
                ),
                for (final s in shown) ...[
                  const Divider(),
                  // Read aloud as one line: the day, then its marks.
                  Semantics(container: true, child: _saturday(s)),
                ],
                if (all.length > first) ...[
                  const Divider(),
                  TextButton(
                    onPressed: () => setState(() => _all = !_all),
                    child: Text(_all
                        ? AppStrings.showLess
                        : AppStrings.showMoreCount(all.length - first)),
                  ),
                ] else
                  const SizedBox(height: 8),
              ],
            ),
    );
  }

  /// The day takes a third of the width, the five marks share the rest.
  Widget _line(Widget day, List<Widget> cells) => Row(
        children: [
          Expanded(flex: 5, child: day),
          for (final c in cells) Expanded(flex: 2, child: Center(child: c)),
        ],
      );

  Widget _head(String label) => Padding(
        padding: const EdgeInsets.fromLTRB(1, 0, 1, 6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ),
      );

  Widget _saturday(ServantSaturday s) => _line(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${s.date.day} ${AppDateUtils.monthName(s.date.month)}',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              if (s.activity)
                const FittedBox(
                    fit: BoxFit.scaleDown, child: ActivityDayTag()),
              if (!s.held)
                const Text(
                  AppStrings.notYet,
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
            ],
          ),
        ),
        [
          for (final (type, label) in _columns)
            _mark(label, s.marks.contains(type), blank: !s.held),
          _prep(s),
        ],
      );

  /// Done or not; nothing at all when [blank] (it could not be done yet).
  Widget _mark(String label, bool done, {bool blank = false}) {
    if (!done && blank) return const SizedBox(height: 44);
    return Semantics(
      label: '$label: ${done ? AppStrings.markDone : AppStrings.markNotDone}',
      child: SizedBox(
        height: 44,
        child: Icon(
          done ? Icons.check_rounded : Icons.remove_rounded,
          size: done ? 22 : 16,
          color: done
              ? AppColors.success
              : AppColors.muted.withValues(alpha: 0.6),
        ),
      ),
    );
  }

  Widget _prep(ServantSaturday s) {
    final prep = s.prep;
    if (prep == null) {
      return _mark(AppStrings.chipPrep, s.marks.contains('lesson_prep'),
          blank: s.activity || !s.held);
    }
    final color = prepStatusColor(prep.status);
    final label = '${AppStrings.lessonPrep}: ${prepStatusLabel(prep.status)}';
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: () => widget.onOpenPrep(prep),
      child: InkWell(
        onTap: () => widget.onOpenPrep(prep),
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 44,
          width: double.infinity,
          child: Center(
            // On its tint, unlike the plain marks: this one opens.
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: statusTint(color, 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(prepStatusIcon(prep.status),
                  size: 18, color: AppColors.readable(color)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The badges side by side: gold when earned, how far along when not. A tap
/// says how the badge is earned.
class ServantBadgeStrip extends StatefulWidget {
  const ServantBadgeStrip({super.key, required this.badges});

  final List<ServantBadgeState> badges;

  @override
  State<ServantBadgeStrip> createState() => _ServantBadgeStripState();
}

class _ServantBadgeStripState extends State<ServantBadgeStrip> {
  ServantBadge? _picked;

  @override
  Widget build(BuildContext context) {
    final badges = widget.badges;
    final picked = _picked;
    return SectionCard(
      title: AppStrings.badgesTitle,
      trailing: Text(
        AppStrings.badgesOf(badges.where((b) => b.earned).length, badges.length),
        style: const TextStyle(fontSize: 13, color: AppColors.muted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final b in badges) Expanded(child: _badge(b))],
          ),
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              picked == null
                  ? AppStrings.badgeTapHint
                  : '${picked.title}: ${picked.rule}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: picked == null ? FontWeight.w400 : FontWeight.w700,
                color: picked == null ? AppColors.muted : AppColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(ServantBadgeState s) {
    final b = s.badge;
    final state = s.earned
        ? AppStrings.badgeEarnedShort
        : AppStrings.progressOf(s.progress, s.target);
    final selected = _picked == b;
    void pick() => setState(() => _picked = selected ? null : b);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '${b.title}: $state',
      excludeSemantics: true,
      onTap: pick,
      child: InkWell(
        onTap: pick,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Column(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: s.earned
                      ? AppColors.goldTint
                      : AppColors.muted.withValues(alpha: 0.10),
                  border: selected
                      ? Border.all(color: AppColors.navy, width: 1.6)
                      : null,
                ),
                child: Icon(
                  b.icon,
                  size: 22,
                  color: s.earned
                      ? AppColors.goldText
                      : AppColors.muted.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                b.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12, height: 1.3, fontWeight: FontWeight.w700),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  state,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    color: s.earned ? AppColors.goldText : AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
