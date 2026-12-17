import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/class_colors.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/skeleton.dart';
import '../../data/models/class_health.dart';
import '../../data/models/reports.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/lesson_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/servant_activity_repository.dart';
import '../../state/session_controller.dart';
import '../attendance/attendance_screen.dart';
import '../children/children_screen.dart';
import '../dashboard/class_health_section.dart';
import 'class_detail_screen.dart';
import 'class_form_screen.dart';
import 'patron_avatar.dart';

export '../../core/theme/class_colors.dart' show classColourIndex;
export 'class_saturday_status.dart' show ClassSaturdayStatus;

/// The «الفصول» tab: the classes as cards, and the children inside each
/// class's page («كل المخدومين» on top lists them all). An admin sees every
/// class; a servant sees only the classes assigned to them, which the
/// policies enforce. A servant with a single class sees that class's page
/// here instead of the cards.
class ClassesScreen extends StatefulWidget {
  const ClassesScreen({super.key, this.showAppBar = false});

  final bool showAppBar;

  /// The class to show directly: a servant's one and only class. Null for
  /// an admin or general servant (every class) and for two or more classes.
  static ClassOverview? onlyClass({
    required bool everyClass,
    required List<ClassOverview> mine,
  }) =>
      !everyClass && mine.length == 1 ? mine.single : null;

  /// [classes] with the [served] ones first, each group in its own order.
  static List<ClassOverview> ownFirst(
    List<ClassOverview> classes,
    Set<String> served,
  ) =>
      [
        for (final c in classes)
          if (served.contains(c.classId)) c,
        for (final c in classes)
          if (!served.contains(c.classId)) c,
      ];

  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  static const _repository = ClassRepository();

  static const _reports = ReportRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<_ClassesData>>();

  /// The classes, then for each what its card says beyond the counts: this
  /// Saturday's attendance, the health score, and (the admin) whether a prep
  /// was sent. Those parts are best effort: one that fails just leaves its
  /// line off the cards.
  Future<_ClassesData> _load() async {
    final session = context.read<SessionController>();
    final yearId = session.currentYear?.id;
    final isAdmin = session.isAdmin;
    final saturday = AppDateUtils.lastSaturday(DateTime.now());
    final (classes, weeks, health, preps, breaks) = await (
      _repository.overview(),
      yearId == null
          ? Future.value(const <String, ClassWeek>{})
          : _reports
              .classWeekOn(yearId: yearId, date: saturday)
              .catchError((Object _) => const <String, ClassWeek>{}),
      yearId == null
          ? Future.value(const <ClassHealth>[])
          : _loadHealth(yearId).catchError((Object _) => const <ClassHealth>[]),
      // Preps are visible to the admin only (and to their own servant).
      isAdmin
          ? const ServantActivityRepository()
              .classesWithPrepOn(saturday)
              .then<Set<String>?>((s) => s)
              .catchError((Object _) => null)
          : Future<Set<String>?>.value(null),
      const LessonRepository()
          .breaks()
          .catchError((Object _) => const <String, LessonBreak>{}),
    ).wait;
    return _ClassesData(
      classes: classes,
      saturday: saturday,
      facts: classCardFacts(
        weeks: weeks,
        health: health,
        prepClasses: preps,
        noLesson: LessonRepository.childrenOff(
            breaks, AppDateUtils.toIsoDate(saturday)),
      ),
    );
  }

  /// The same score as متابعة الفصول: the health rows with the year's
  /// attendance % joined in.
  static Future<List<ClassHealth>> _loadHealth(String yearId) async {
    final (health, scores) = await (
      _reports.classHealth(yearId),
      _reports.classScores(yearId),
    ).wait;
    return ClassHealth.joinAttendance(health, {
      for (final s in scores) s.classId: s.percentage,
    });
  }

  /// This class's attendance for [date], then back to the list.
  Future<void> _record(String classId, DateTime date) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AttendanceScreen(
          showAppBar: true,
          initialClassId: classId,
          initialDate: date,
        ),
      ),
    );
  }

  Future<void> _reload() async {
    await _sectionKey.currentState?.reload();
    if (mounted) await context.read<SessionController>().refreshClasses();
  }

  /// Opens [screen], and reloads on the way back only when something was
  /// saved meanwhile (every save marks the data changed), so just looking
  /// costs nothing.
  Future<void> _push(Widget screen) async {
    final session = context.read<SessionController>();
    final before = session.dataVersion;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted && session.dataVersion != before) await _reload();
  }

  Future<void> _add() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const ClassFormScreen()),
    );
    if (added == true) await _reload();
  }

  /// What the class's score is made of, and its page.
  Future<void> _showHealth(ClassHealth health) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: ClassHealthDetail(
              health: health,
              onOpenClass: () {
                Navigator.of(sheet).pop();
                _push(ClassDetailScreen(classId: health.classId));
              },
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final isAdmin = session.isAdmin;
    final everyClass = session.canViewAllClasses;

    // A servant with one class gets that class itself: a list holding one
    // card would only be a tap in the way. Its children are on that page.
    final onlyClass = ClassesScreen.onlyClass(
      everyClass: everyClass,
      mine: session.myClasses,
    );

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(
                  everyClass ? AppStrings.classesTitle : AppStrings.myClasses),
            )
          : null,
      body: SafeArea(
        child: onlyClass != null
            ? ClassDetailScreen(
                key: ValueKey(onlyClass.classId),
                classId: onlyClass.classId,
                embedded: true,
              )
            : _buildGrid(isAdmin: isAdmin, everyClass: everyClass),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              heroTag: null,
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.addClass),
            )
          : null,
    );
  }

  Widget _buildGrid({required bool isAdmin, required bool everyClass}) {
    return AsyncSection<_ClassesData>(
      loading: const SkeletonList(),
      key: _sectionKey,
      load: _load,
      builder: (context, data, reload) {
        final session = context.watch<SessionController>();
        final classes = session.hasExtraView
            ? ClassesScreen.ownFirst(
                data.classes, {for (final c in session.myClasses) c.classId})
            : data.classes;
        if (classes.isEmpty) {
          return ListView(
            children: [
              const SizedBox(height: 40),
              EmptyState(
                icon: Icons.class_outlined,
                title: everyClass
                    ? AppStrings.noClasses
                    : AppStrings.noClassesAssigned,
                body: everyClass ? null : AppStrings.noClassesAssignedBody,
                action: isAdmin
                    ? FilledButton.icon(
                        onPressed: _add,
                        icon: const Icon(Icons.add),
                        label: const Text(AppStrings.addClass),
                      )
                    : null,
              ),
            ],
          );
        }

        ClassCard card(ClassOverview c) => ClassCard(
              overview: c,
              accent: classAccent(c.classId),
              saturday: data.saturday,
              facts: data.facts[c.classId] ?? const ClassCardFacts(),
              onRecord: session.canTakeAttendance(c.classId)
                  ? () => _record(c.classId, data.saturday)
                  : null,
              onTap: () => _push(ClassDetailScreen(classId: c.classId)),
              onHealth: switch (data.facts[c.classId]?.health) {
                final health? => () => _showHealth(health),
                null => null,
              },
              servantsKnown: !session.isOutsideClass(c.classId),
            );

        return LayoutBuilder(
          builder: (context, constraints) {
            // One class per row on a phone, a few side by side when wide.
            final columns = constraints.maxWidth >= 1100
                ? 3
                : constraints.maxWidth >= 700
                    ? 2
                    : 1;
            final rows = <List<ClassOverview>>[
              for (var i = 0; i < classes.length; i += columns)
                classes.sublist(i, math.min(i + columns, classes.length)),
            ];
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 12, 16, isAdmin ? 96 : 24),
                children: [
                  FadeSlideIn(
                    child: AllChildrenRow(
                      children: classes
                          .where((c) => c.isActive)
                          .fold(0, (sum, c) => sum + c.activeChildren),
                      absent: data.facts.values
                          .fold(0, (sum, f) => sum + (f.absent ?? 0)),
                      onTap: () => _push(const ChildrenScreen(
                          showAppBar: true, allClasses: true)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final (r, row) in rows.indexed) ...[
                    if (r > 0) const SizedBox(height: 8),
                    // Each card takes the height its tags need. Matching the
                    // row's heights (IntrinsicHeight) guessed too short on a
                    // phone once the tags wrapped, and the cards overflowed.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < columns; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: i < row.length
                                ? FadeSlideIn(
                                    index: r * columns + i + 1,
                                    child: card(row[i]),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _ClassesData {
  const _ClassesData({
    required this.classes,
    required this.saturday,
    required this.facts,
  });

  final List<ClassOverview> classes;
  final DateTime saturday;
  final Map<String, ClassCardFacts> facts;
}

/// What one class card shows beyond the class's own counts. Every part may
/// be unknown (null): its line is then left off the card.
class ClassCardFacts {
  const ClassCardFacts({
    this.week,
    this.score,
    this.level,
    this.prepSent,
    this.absent,
    this.health,
  });

  /// This Saturday's session; null when the class did not meet then.
  final ClassWeek? week;

  /// The health score (0-100) and its colour, as in متابعة الفصول.
  final int? score;
  final HealthLevel? level;

  /// A lesson prep was sent for this Saturday; null when not known (not the
  /// admin, a day with no lesson, or the class did not meet).
  final bool? prepSent;

  /// Children absent two Saturdays or more in a row; null when not known.
  final int? absent;

  /// What the score is made of, for the sheet under the ring.
  final ClassHealth? health;
}

/// Puts the loaded parts together per class. [prepClasses] null means the
/// preps could not be read (or are not the caller's to read); [noLesson]
/// marks a Saturday with no lesson, when no prep is expected.
@visibleForTesting
Map<String, ClassCardFacts> classCardFacts({
  required Map<String, ClassWeek> weeks,
  required List<ClassHealth> health,
  required Set<String>? prepClasses,
  required bool noLesson,
}) {
  final byHealth = {for (final h in health) h.classId: h};
  final ids = {...weeks.keys, ...byHealth.keys};
  return {
    for (final id in ids)
      id: ClassCardFacts(
        week: weeks[id],
        score: byHealth[id]?.score,
        level: byHealth[id]?.level,
        absent: byHealth[id]?.absent2plus,
        health: byHealth[id],
        prepSent: prepClasses == null || noLesson || weeks[id] == null
            ? null
            : prepClasses.contains(id),
      ),
  };
}

/// «كل المخدومين»: every child of every class, with their filters, one tap
/// away from the classes.
@visibleForTesting
class AllChildrenRow extends StatelessWidget {
  const AllChildrenRow({
    super.key,
    required this.children,
    required this.absent,
    required this.onTap,
  });

  final int children;

  /// Absent two Saturdays or more, over every class.
  final int absent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.skyTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.diversity_3_rounded,
                    color: AppColors.skyText),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${AppStrings.allChildren} · $children',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      absent > 0
                          ? AppStrings.needFollowUpCount(absent)
                          : AppStrings.allChildrenHint,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            absent > 0 ? FontWeight.w700 : FontWeight.w400,
                        color:
                            absent > 0 ? AppColors.coralText : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(AppIcons.forward, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One class as a list row: its patron in a ring of the class colour, the
/// name and children count, the health ring, then only what needs a look
/// (this Saturday not recorded, no servant, absences) on one short line.
@visibleForTesting
class ClassCard extends StatelessWidget {
  const ClassCard({
    super.key,
    required this.overview,
    required this.accent,
    required this.saturday,
    required this.facts,
    required this.onRecord,
    required this.onTap,
    this.onHealth,
    this.servantsKnown = true,
  });

  final Color accent;
  final ClassOverview overview;
  final DateTime saturday;
  final ClassCardFacts facts;
  final VoidCallback? onRecord;

  /// False for a class whose servants this person cannot see: it is not
  /// reported as having none.
  final bool servantsKnown;
  final VoidCallback onTap;

  /// The ring tapped: what the score is made of.
  final VoidCallback? onHealth;

  @override
  Widget build(BuildContext context) {
    final week = facts.week;
    final active = overview.isActive;
    final noServant = active && servantsKnown && overview.servantsCount == 0;
    final notRecorded = active && week != null && !week.recorded;
    final absent = facts.absent;
    // «✓ تمام» only when nothing else on the row needs a look.
    final allGood = active && absent == 0 && !notRecorded && !noServant;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 10, 12),
          child: Row(
            children: [
              // The patron in a ring of the class colour.
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [accent, accent.withValues(alpha: 0.6)],
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  // Flies into the class page when the card is opened.
                  child: Hero(
                    tag: patronHeroTag(overview.classId),
                    child: PatronAvatar(
                        photoPath: overview.patronPhotoPath, size: 44),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The name and its count side by side; when the row is
                    // too narrow the count moves under the name instead of
                    // either being cut.
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          overview.className,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        _Tag(
                          text: '${overview.activeChildren} '
                              '${AppStrings.pillChildren}',
                          color: AppColors.sky,
                        ),
                        if (!active) const StatusBadge(isActive: false),
                      ],
                    ),
                    if (overview.patronName != null)
                      Text(
                        overview.patronName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    if (noServant ||
                        notRecorded ||
                        (active && (absent ?? 0) > 0) ||
                        allGood)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (notRecorded)
                              _Tag(
                                text: AppStrings.notRecordedShort,
                                color: AppColors.gold,
                                icon: Icons.how_to_reg_outlined,
                                onTap: onRecord,
                                tooltip: AppStrings.recordSaturday(
                                  '${saturday.day} '
                                  '${AppDateUtils.monthName(saturday.month)}',
                                ),
                              ),
                            if (noServant)
                              const _Tag(
                                text: AppStrings.classNeedsServant,
                                color: AppColors.danger,
                                icon: Icons.person_off_outlined,
                              ),
                            if (active && (absent ?? 0) > 0)
                              _Tag(
                                text: AppStrings.absentCount(absent!),
                                color: AppColors.coral,
                                icon: Icons.notifications_active_outlined,
                              ),
                            if (allGood)
                              const _Tag(
                                text: AppStrings.allGood,
                                color: AppColors.success,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (active && facts.score != null && facts.level != null) ...[
                const SizedBox(width: 6),
                HealthRing(
                  score: facts.score!,
                  level: facts.level!,
                  onTap: onHealth,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The health score in a small ring, in the colour of its level, with the
/// level in words under it.
@visibleForTesting
class HealthRing extends StatelessWidget {
  const HealthRing({
    super.key,
    required this.score,
    required this.level,
    this.onTap,
  });

  final int score;
  final HealthLevel level;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = ClassHealthSection.colorOf(level);
    final label = ClassHealthSection.labelOf(level);
    return Tooltip(
      message: '$label · ${AppStrings.healthChipTooltip(score)}',
      child: Semantics(
        label: '${AppStrings.healthShort}: $label، $score%',
        button: onTap != null,
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 72,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: CircularProgressIndicator(
                            value: score.clamp(0, 100) / 100,
                            strokeWidth: 4,
                            color: color,
                            backgroundColor:
                                AppColors.navy.withValues(alpha: 0.08),
                          ),
                        ),
                      ),
                      Text(
                        '$score%',
                        textDirection: TextDirection.ltr,
                        // The ring does not grow with the text.
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.readable(color),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.readable(color),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small coloured label on a class card; tappable when [onTap] is given.
class _Tag extends StatelessWidget {
  const _Tag({
    required this.text,
    required this.color,
    this.icon,
    this.onTap,
    this.tooltip,
  });

  final String text;
  final Color color;
  final IconData? icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.readable(color);
    Widget tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: statusTint(color, 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: ink),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap != null) {
      tag = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: tag,
        ),
      );
    }
    return tooltip == null ? tag : Tooltip(message: tooltip!, child: tag);
  }
}
