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

// One servant's year, for the admin and on the servant's own «خدمتي»: each
// fact once. The year's numbers, one line per Saturday, and the badges.

/// One thing to do about the preps, on top of the page only while there is
/// one: for the admin a prep to review, for the servant a comment to read.
class PrepStrip extends StatelessWidget {
  /// «تحضير مستني مراجعة — راجعها».
  PrepStrip.waiting({super.key, required int count, required this.onTap})
      : icon = Icons.hourglass_top_rounded,
        text = AppStrings.prepsWaitingReview(count),
        action = AppStrings.prepsReview,
        color = AppColors.warningText,
        tint = AppColors.goldTint;

  /// «تحضير عليه تعليق — افتحه».
  PrepStrip.commented({super.key, required int count, required this.onTap})
      : icon = Icons.chat_bubble_rounded,
        text = AppStrings.prepsCommentedCount(count),
        action = AppStrings.openComment,
        color = AppColors.skyText,
        tint = AppColors.skyTint;

  final IconData icon;
  final String text;
  final String action;
  final Color color;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: tint,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                action,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              Icon(AppIcons.forward, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// «السنة دي»: how many Saturdays the servant did each activity, as a bar and
/// «5 من 11», then (for the admin) the month's report to send.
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
    this.title = AppStrings.thisYear,
    this.onReport,
  });

  final String title;

  final int sundaySchool;
  final int servantMeeting;
  final int visit;
  final int confession;
  final int preps;

  /// The Saturdays held so far (one per date).
  final int heldSessions;

  /// Of those, the ones a prep is expected for (no نشاط ترفيهي).
  final int prepSessions;

  /// Null on the servant's own page: no report button.
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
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
          if (onReport != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onReport,
              icon: const WhatsAppIcon(size: 20),
              label: const Text(AppStrings.sendMonthReport),
            ),
          ],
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
    this.prepMissing = false,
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

  /// Gone by with a lesson and no prep, sent or ticked by hand.
  final bool prepMissing;

  static String _key(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// A prep waiting for review outranks one with a comment, then an accepted.
  static int _rank(LessonPrep p) => p.isPending
      ? 0
      : p.isCommented
          ? 1
          : 2;

  /// The [held] Saturdays, and any other day in [preps], latest first.
  /// [prepDays] are the ones a prep had to be sent for.
  static List<ServantSaturday> listOf({
    required Iterable<DateTime> held,
    required Iterable<ServantAttendance> marks,
    required Iterable<LessonPrep> preps,
    Iterable<DateTime> activityDays = const [],
    Iterable<DateTime> prepDays = const [],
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
    final due = prepDays.map(_key).toSet();
    return [
      for (final MapEntry(key: k, value: date) in days.entries)
        ServantSaturday(
          date: date,
          marks: markOf[k] ?? const {},
          prep: prepOf[k],
          activity: activity.contains(k),
          held: heldKeys.contains(k),
          prepMissing: due.contains(k) &&
              prepOf[k] == null &&
              !(markOf[k]?.contains('lesson_prep') ?? false),
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }
}

/// «كل سبت»: one line per Saturday and a column per activity, so a gap shows
/// by looking down its column: the activity's icon on green when done, pale
/// when not. A prep opens from its own cell.
class ServantSaturdaysCard extends StatefulWidget {
  const ServantSaturdaysCard({
    super.key,
    required this.saturdays,
    required this.onOpenPrep,
    this.onUpload,
  });

  /// Latest first.
  final List<ServantSaturday> saturdays;
  final ValueChanged<LessonPrep> onOpenPrep;

  /// The servant's own page: sends the prep of a Saturday that has none.
  final ValueChanged<DateTime>? onUpload;

  static const firstShown = 5;

  @override
  State<ServantSaturdaysCard> createState() => _ServantSaturdaysCardState();
}

class _ServantSaturdaysCardState extends State<ServantSaturdaysCard> {
  static const _columns = [
    ('sunday_school', AppStrings.chipService, AppIcons.sundaySchool),
    ('servant_meeting', AppStrings.chipMeeting, AppIcons.servantMeeting),
    ('visit', AppStrings.visitShort, AppIcons.visit),
    ('confession', AppStrings.confessionShort, AppIcons.confession),
  ];

  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.saturdays;
    const first = ServantSaturdaysCard.firstShown;
    final shown = _all ? all : all.take(first).toList();
    final missing = widget.onUpload == null
        ? 0
        : all.where((s) => s.prepMissing).length;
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
                if (missing > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      AppStrings.missingPrepsHint(missing),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.coralText,
                      ),
                    ),
                  ),
                // Each mark below says its column to a screen reader.
                ExcludeSemantics(
                  child: _line(
                    const SizedBox.shrink(),
                    [
                      for (final (_, label, _) in _columns) _head(label),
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
          for (final (type, label, icon) in _columns)
            _mark(label, icon, s.marks.contains(type), blank: !s.held),
          _prep(s),
        ],
      );

  /// Done or not; nothing at all when [blank] (it could not be done yet).
  Widget _mark(String label, IconData icon, bool done, {bool blank = false}) {
    if (!done && blank) return const SizedBox(height: 44);
    return Semantics(
      label: '$label: ${done ? AppStrings.markDone : AppStrings.markNotDone}',
      child: SizedBox(
        height: 44,
        child: Center(
          child: done
              ? _disc(icon, AppColors.success)
              : Icon(icon,
                  size: 18, color: AppColors.muted.withValues(alpha: 0.35)),
        ),
      ),
    );
  }

  /// An icon on its tint; [ring] marks the ones that open.
  Widget _disc(IconData icon, Color color, {bool ring = false}) => Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: statusTint(color, 0.16),
          shape: BoxShape.circle,
          border: ring
              ? Border.all(color: color.withValues(alpha: 0.6), width: 1.4)
              : null,
        ),
        child: Icon(icon, size: 18, color: AppColors.readable(color)),
      );

  Widget _prep(ServantSaturday s) {
    final prep = s.prep;
    final upload = widget.onUpload;
    if (prep == null) {
      if (s.prepMissing && upload != null) {
        return _button(
          label: AppStrings.submitLessonPrep,
          onTap: () => upload(s.date),
          child: _disc(Icons.upload_rounded, AppColors.coral, ring: true),
        );
      }
      return _mark(AppStrings.chipPrep, Icons.assignment_outlined,
          s.marks.contains('lesson_prep'),
          blank: s.activity || !s.held);
    }
    final disc = _disc(prepStatusIcon(prep.status), prepStatusColor(prep.status),
        ring: true);
    // Only for the servant: an accepted prep can carry a comment to read, or
    // be shared with the others as an example.
    final (IconData, Color, String)? note = upload == null
        ? null
        : prep.isShared
            ? (
                Icons.star_rounded,
                AppColors.gold,
                AppStrings.prepSharedAsExample
              )
            : prep.isAccepted && (prep.adminComment ?? '').isNotEmpty
                ? (
                    Icons.chat_bubble_rounded,
                    AppColors.sky,
                    AppStrings.prepCommented
                  )
                : null;
    return _button(
      label: [
        '${AppStrings.lessonPrep}: ${prepStatusLabel(prep.status)}',
        if (note != null) note.$3,
      ].join('، '),
      onTap: () => widget.onOpenPrep(prep),
      child: note == null
          ? disc
          : Stack(
              clipBehavior: Clip.none,
              children: [
                disc,
                PositionedDirectional(
                  top: -4,
                  end: -4,
                  child: Container(
                    padding: const EdgeInsets.all(1),
                    decoration: const BoxDecoration(
                        color: AppColors.card, shape: BoxShape.circle),
                    child: Icon(note.$1, size: 13, color: note.$2),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _button({
    required String label,
    required VoidCallback onTap,
    required Widget child,
  }) =>
      Semantics(
        container: true,
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 44,
            width: double.infinity,
            child: Center(child: child),
          ),
        ),
      );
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
