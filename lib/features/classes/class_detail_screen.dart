import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../messages/parent_messages_screen.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/scroll_hint.dart';
import '../../data/models/child.dart';
import '../../data/models/class_health.dart';
import '../../data/models/profile.dart';
import '../../data/models/reports.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/lesson_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../state/session_controller.dart';
import '../attendance/attendance_history_screen.dart';
import '../attendance/attendance_screen.dart';
import '../badges/class_champions.dart';
import '../children/follow_servant_widgets.dart';
import '../children/absence_followup_screen.dart';
import '../children/birthday_screen.dart';
import '../children/child_contact_sheet.dart';
import '../children/child_filters.dart';
import '../children/missing_info.dart';
import '../children/child_form_screen.dart';
import '../reports/reports_screen.dart';
import '../children/child_profile_screen.dart';
import '../children/child_tile.dart';
import '../children/contacts_export_screen.dart';
import '../dashboard/class_health_section.dart';
import '../excel/import_children_screen.dart';
import '../servants/servant_assignments_screen.dart' show addServantToClass;
import 'class_follow_up_strip.dart';
import 'class_form_screen.dart';
import 'class_page_actions.dart';
import 'class_saturday_status.dart';
import 'class_servants_card.dart';
import 'patron_avatar.dart';

/// Everything about one class: its counters, its servants, and its children
/// with the same filtering as the main directory.
class ClassDetailScreen extends StatefulWidget {
  const ClassDetailScreen({
    super.key,
    required this.classId,
    this.embedded = false,
  });

  final String classId;

  /// Shown inside the Classes tab (a servant with one class) rather than
  /// pushed: no app bar of its own, the name and menu head the page instead.
  final bool embedded;

  @override
  State<ClassDetailScreen> createState() => _ClassDetailScreenState();
}

class _ClassDetailScreenState extends State<ClassDetailScreen> {
  static const _classes = ClassRepository();
  static const _children = ChildRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<_ClassDetail>>();
  final _searchController = TextEditingController();
  final _scroll = ScrollController();

  /// Whether the page is scrolled far enough to offer «للأعلى».
  final _showTop = ValueNotifier<bool>(false);

  ChildFilter _filter = const ChildFilter();

  /// «أخبار الفصل» (the default) instead of the children.
  bool _about = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final far = _scroll.hasClients && _scroll.offset > 600;
      if (far != _showTop.value) _showTop.value = far;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _showTop.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // Five independent reads, side by side.
  Future<_ClassDetail> _load() async {
    final (overview, servants, children, streaks, week, health,
            declining) =
        await (
      _classes.overviewById(widget.classId),
      _classes.servantsOfClass(widget.classId),
      _children.byClass(widget.classId, includeInactive: true),
      _loadStreaks(),
      _loadWeek(),
      _loadHealth(),
      _loadDeclining(),
    ).wait;
    if (overview == null) {
      throw AppFailure(AppStrings.noPermission);
    }
    return _ClassDetail(
      overview: overview,
      servants: servants,
      children: children,
      streaks: streaks ?? const {},
      // Unknown runs leave the absence chip narrowing nothing, not everything.
      absentIds:
          streaks == null ? null : ChildFilter.absentIdsOf(streaks.values),
      week: week,
      health: health,
      declining: declining,
    );
  }

  /// Children of this class whose attendance is going down; a hint, empty on
  /// failure.
  Future<List<ChildTrend>> _loadDeclining() async {
    try {
      final yearId = context.read<SessionController>().currentYear?.id;
      if (yearId == null) return const [];
      final all = await const ReportRepository().decliningChildren(yearId: yearId);
      return [
        for (final t in all)
          if (t.classId == widget.classId) t,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// This class's health, as in متابعة الفصول: a hint for «أخبار الفصل», null
  /// on failure.
  Future<ClassHealth?> _loadHealth() async {
    try {
      final yearId = context.read<SessionController>().currentYear?.id;
      if (yearId == null) return null;
      const reports = ReportRepository();
      final (health, scores) = await (
        reports.classHealth(yearId),
        reports.classScores(yearId),
      ).wait;
      final joined = ClassHealth.joinAttendance(health, {
        for (final s in scores) s.classId: s.percentage,
      });
      for (final h in joined) {
        if (h.classId == widget.classId) return h;
      }
      return null;
    } catch (_) {
      return null;
    }
  }


  /// This Saturday's attendance for the class: a hint, null when unknown, and
  /// also null on a Saturday with no lesson (nothing to record then).
  Future<_Week?> _loadWeek() async {
    try {
      final yearId = context.read<SessionController>().currentYear?.id;
      if (yearId == null) return null;
      final saturday = AppDateUtils.lastSaturday(DateTime.now());
      final (weeks, breaks) = await (
        const ReportRepository().classWeekOn(yearId: yearId, date: saturday),
        const LessonRepository().breaks(),
      ).wait;
      if (LessonRepository.childrenOff(
          breaks, AppDateUtils.toIsoDate(saturday))) {
        return null;
      }
      final week = weeks[widget.classId];
      return week == null ? null : _Week(saturday, week);
    } catch (_) {
      return null;
    }
  }

  Future<void> _openChampions(ClassOverview overview) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ClassChampionsScreen(
            classId: overview.classId,
            className: overview.className,
          ),
        ),
      );

  /// The runs are a hint on top of the page: a failure leaves them out (null)
  /// rather than breaking the class screen.
  Future<Map<String, ChildStreak>?> _loadStreaks() async {
    try {
      final yearId = context.read<SessionController>().currentYear?.id;
      if (yearId == null) return null;
      final list = await const ReportRepository()
          // From one missed Saturday, for the «غاب N» pill and its chip.
          .streaks(yearId: yearId, classId: widget.classId, minAbsent: 1);
      return {for (final s in list) s.childId: s};
    } catch (_) {
      return null;
    }
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _addChild() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ChildFormScreen(initialClassId: widget.classId),
      ),
    );
    if (added == true) await _reload();
  }

  Future<void> _openChild(Child child) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChildProfileScreen(childId: child.id),
      ),
    );
    await _reload();
  }

  Future<void> _importChildren() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ImportChildrenScreen(initialClassId: widget.classId),
      ),
    );
    await _reload();
  }

  Future<void> _takeAttendance() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AttendanceScreen(
          showAppBar: true,
          initialClassId: widget.classId,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AttendanceHistoryScreen(initialClassId: widget.classId),
      ),
    );
    await _reload();
  }

  Future<void> _edit(SchoolClass current) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ClassFormScreen(existing: current),
      ),
    );
    if (saved == true) await _reload();
  }

  Future<void> _toggleArchive(ClassOverview overview) async {
    final archiving = overview.isActive;
    final confirmed = await Ui.confirm(
      context,
      title: archiving ? AppStrings.archiveClass : AppStrings.restoreClass,
      message: archiving ? AppStrings.confirmArchiveClass : null,
      destructive: archiving,
    );
    if (!confirmed || !mounted) return;

    final ok = await Ui.runGuarded(
      context,
      () => _classes.setActive(overview.classId, !archiving),
      successMessage: AppStrings.saved,
    );
    if (!ok || !mounted) return;

    await context.read<SessionController>().refreshClasses();
    await _reload();
  }

  Future<void> _delete(ClassOverview overview) async {
    final confirmed = await Ui.confirm(
      context,
      title: AppStrings.deleteClass,
      message: AppStrings.confirmDeleteClass,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await _classes.delete(overview.classId);
    } catch (e) {
      if (!mounted) return;
      // The restrict constraint is the expected outcome for a class that still
      // has children, so it gets an instruction rather than a raw error.
      final isInUse = e is AppFailure && e.code == '23503';
      Ui.info(
        context,
        isInUse ? AppStrings.classHasChildren : '$e',
      );
      return;
    }

    if (!mounted) return;
    await context.read<SessionController>().refreshClasses();
    if (!mounted) return;
    Ui.success(context, AppStrings.classDeleted);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final isAdmin = session.isAdmin;

    return Scaffold(
      // A long class: one tap back to the top.
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: _showTop,
        builder: (_, show, __) => AnimatedScale(
          scale: show ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: FloatingActionButton.small(
            heroTag: 'class-top-${widget.classId}',
            tooltip: AppStrings.backToTop,
            onPressed: show
                ? () => _scroll.animateTo(0,
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic)
                : null,
            child: const Icon(Icons.keyboard_arrow_up_rounded),
          ),
        ),
      ),
      body: AsyncSection<_ClassDetail>(
        key: _sectionKey,
        load: _load,
        builder: (context, data, reload) {
          final overview = data.overview;
          final visible =
              _filter.apply(data.children, absentIds: data.absentIds);
          final totalVisible = _filter.poolSize(data.children);

          // أمين الخدمة manages the class; a servant of this class can edit it
          // (the database allows exactly that) but not archive or delete it.
          final canManage = isAdmin || session.serves(overview.classId);
          final canEditChildren = session.canEditChildren(overview.classId);
          final Widget? menu = !canManage
              ? null
              : PopupMenuButton<_ClassAction>(
                  iconColor: widget.embedded ? Colors.white : null,
                  onSelected: (action) => switch (action) {
                    _ClassAction.edit => _edit(overview.asClass),
                    _ClassAction.import => _importChildren(),
                    _ClassAction.archive => _toggleArchive(overview),
                    _ClassAction.delete => _delete(overview),
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem<_ClassAction>(
                      value: _ClassAction.edit,
                      child: Text(AppStrings.editClass),
                    ),
                    // The general servant reads the children only.
                    if (canEditChildren)
                      const PopupMenuItem<_ClassAction>(
                        value: _ClassAction.import,
                        child: Text(AppStrings.importChildren),
                      ),
                    if (isAdmin)
                      PopupMenuItem<_ClassAction>(
                        value: _ClassAction.archive,
                        child: Text(
                          overview.isActive
                              ? AppStrings.archiveClass
                              : AppStrings.restoreClass,
                        ),
                      ),
                    if (isAdmin)
                      const PopupMenuItem<_ClassAction>(
                        value: _ClassAction.delete,
                        child: Text(
                          AppStrings.deleteClass,
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ),
                  ],
                );

          // Pull down to reload; the old page stays on screen meanwhile.
          return ScrollHint(
              child: RefreshIndicator(
            onRefresh: reload,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (!widget.embedded)
                  SliverAppBar(
                    title: Text(overview.className),
                    pinned: true,
                    actions: [if (menu != null) menu],
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  sliver: SliverList.list(
                    children: [
                      // The class, its counts and this Saturday, in one card.
                      FadeSlideIn(
                        index: 0,
                        child: _hero(
                          overview,
                          widget.embedded ? menu : null,
                          footer: _saturday(data, overview),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // A light row of round icons, not a row of cards.
                      FadeSlideIn(
                        index: 1,
                        child: _actions(
                          canMessage: canManage,
                          // The general servant reads the children only.
                          canAdd: canEditChildren,
                          onMessage: () => _messageFamilies(
                              visible, overview.classId, overview.className),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FadeSlideIn(
                        index: 2,
                        child: ClassSectionSwitch(
                          about: _about,
                          children: overview.activeChildren,
                          onChanged: (about) => setState(() => _about = about),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                if (_about)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    sliver: SliverList.list(
                      children: [
                        // How the class is doing, first and in words.
                        if (data.health != null) ...[
                          SectionCard(
                            title: AppStrings.classHealthHow,
                            icon: Icons.monitor_heart_outlined,
                            accent:
                                ClassHealthSection.colorOf(data.health!.level),
                            child: ClassHealthDetail(
                              health: data.health!,
                              inClass: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        _followUp(data, overview.classId),
                        if (!context
                            .read<SessionController>()
                            .isOutsideClass(overview.classId))
                          _servants(data.servants, overview),
                      ],
                    ),
                  ),
                if (!_about)
                  SliverToBoxAdapter(
                    child: ChildFilterBar(
                      filter: _filter,
                      searchController: _searchController,
                      resultCount: visible.length,
                      totalCount: totalVisible,
                      // A class of only girls (or only boys) needs no gender chips.
                      showGender:
                          overview.boysCount > 0 && overview.girlsCount > 0,
                      onChanged: (next) => setState(() => _filter = next),
                    ),
                  ),
                if (!_about && visible.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: EmptyState(
                        icon: Icons.groups_outlined,
                        title: data.children.isEmpty
                            ? AppStrings.noChildren
                            : AppStrings.noData,
                        body: data.children.isEmpty
                            ? AppStrings.noChildrenBody
                            : AppStrings.clearFilters,
                      ),
                    ),
                  )
                else if (!_about)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final child = visible[index];
                        final streak = data.streaks[child.id];
                        final tile = ChildTile(
                          child: child,
                          presentStreak: streak?.presentStreak ?? 0,
                          absentStreak: streak?.absentStreak ?? 0,
                          onTap: () => _openChild(child),
                          // Call or WhatsApp from the row, or swipe it.
                          onContact: () =>
                              showChildContactSheet(context, child),
                        );
                        // Only the first screenful slides in; rows further
                        // down appear at once so scrolling never waits.
                        return index < 12
                            ? FadeSlideIn(index: index, child: tile)
                            : tile;
                      },
                    ),
                  ),
              ],
            ),
          ));
        },
      ),
    );
  }

  /// The class at a glance: patron, name (when embedded, with the menu), the
  /// counts in one quiet line, and [footer] (this Saturday) under a hairline.
  Widget _hero(ClassOverview overview, Widget? menu, {Widget? footer}) {
    final mixed = overview.boysCount > 0 && overview.girlsCount > 0;
    final session = context.read<SessionController>();
    final isAdmin = session.isAdmin;
    // Another class's servants are hidden: say nothing about them.
    final hidden = session.isOutsideClass(overview.classId);
    final noServant =
        !hidden && overview.isActive && overview.servantsCount == 0;
    const onNavy = Colors.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
          ),
        ),
        child: Stack(
          children: [
            // A soft ring behind the content, for depth.
            PositionedDirectional(
              top: -40,
              start: -30,
              child: _Ring(size: 120, alpha: 0.07),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      // Flies in from the class's card in the list.
                      Hero(
                        tag: patronHeroTag(overview.classId),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: AppColors.gold.withValues(alpha: 0.9),
                                width: 2),
                          ),
                          child: PatronAvatar(
                              photoPath: overview.patronPhotoPath, size: 50),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.embedded)
                              Text(
                                overview.className,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: onNavy,
                                ),
                              ),
                            // The patron saint's name on its own.
                            Text(
                              overview.patronName ?? AppStrings.noPatron,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: widget.embedded ? 13 : 15,
                                fontWeight: widget.embedded
                                    ? FontWeight.w600
                                    : FontWeight.w800,
                                height: 1.3,
                                color: onNavy.withValues(
                                    alpha: overview.patronName == null
                                        ? 0.65
                                        : 0.92),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (menu != null) menu,
                    ],
                  ),
                  const SizedBox(height: 10),
                  // The class in a few words, on one quiet line.
                  Text(
                    [
                      AppStrings.childrenInClass(overview.activeChildren),
                      if (mixed) ...[
                        AppStrings.boysCountText(overview.boysCount),
                        AppStrings.girlsCountText(overview.girlsCount),
                      ],
                      if (!noServant && !hidden)
                        AppStrings.servantsInClass(overview.servantsCount),
                    ].join('  ·  '),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: onNavy.withValues(alpha: 0.85),
                    ),
                  ),
                  // The one fact worth a pill: a class with no servant.
                  if (noServant) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _HeroFact(
                        icon: Icons.person_off_rounded,
                        text: AppStrings.classHasNoServant,
                        // The admin can fix it from here.
                        onTap: isAdmin ? () => _addServant(overview) : null,
                      ),
                    ),
                  ],
                  if (overview.description != null &&
                      overview.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      overview.description!,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: onNavy.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                  if (footer != null) ...[
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      color: onNavy.withValues(alpha: 0.14),
                    ),
                    const SizedBox(height: 10),
                    footer,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// «هذا السبت», for the foot of the navy header: recorded (who came) or
  /// not yet (with the button), and when it is not known, the last Saturday
  /// on record.
  Widget _saturday(_ClassDetail data, ClassOverview overview) {
    final week = data.week;
    if (week != null && overview.isActive) {
      final date = week.date;
      return ClassSaturdayStatus(
        recorded: week.week.recorded,
        day: '${date.day} ${AppDateUtils.monthName(date.month)}',
        present: week.week.present,
        children: week.week.children,
        onRecord: context
                .read<SessionController>()
                .canTakeAttendance(overview.classId)
            ? _takeAttendance
            : null,
        onDark: true,
      );
    }
    final last = overview.lastSessionDate == null
        ? AppStrings.noAttendanceYet
        : AppDateUtils.formatDayDate(overview.lastSessionDate!);
    final quiet = Colors.white.withValues(alpha: 0.8);
    return Row(
      children: [
        Icon(Icons.event_available_outlined, size: 18, color: quiet),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${AppStrings.lastAttendance}: $last',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: quiet,
            ),
          ),
        ),
      ],
    );
  }

  /// «متابعة الفصل»: what needs a look, counted from what the page loaded.
  Widget _followUp(_ClassDetail data, String classId) {
    final now = DateTime.now();
    final active = [
      for (final c in data.children)
        if (c.isActive) c,
    ];
    final streaks = data.streaks.values;
    final ids = {widget.classId};
    // Absent and not followed up yet, the same as the follow-up screen.
    final byId = {for (final c in active) c.id: c};
    final toFollow = {
      for (final s in streaks)
        if (byId.containsKey(s.childId) && needsFollowUp(s, byId[s.childId]))
          s.childId,
    };
    final showTeam = data.servants.isNotEmpty &&
        active.isNotEmpty &&
        !context.read<SessionController>().isOutsideClass(classId);
    final strip = ClassFollowUpStrip(
      team: showTeam
          ? FollowTeamSection(
              // Reloads its names when the servants change.
              key: ValueKey('team|${data.servants.length}|$classId'),
              classId: classId,
              children: active,
              toFollow: toFollow,
              onChanged: _reload,
            )
          : null,
      absent: toFollow.length,
      birthdays: active
          .where((c) => c.birthDate != null && c.birthDate!.month == now.month)
          .length,
      // The same numbers as «متابعة المخدومين» on this class.
      missing: MissingInfo.filter(active, null).length,
      declining: data.declining
          .where((t) => byId.containsKey(t.childId))
          .length,
      onDeclining: () => _openScreen(AbsenceFollowUpScreen(
          initialClassIds: ids, initialKind: FollowKind.declining)),
      onAbsent: () => _openScreen(AbsenceFollowUpScreen(
          initialClassIds: ids, initialKind: FollowKind.absent)),
      onBirthdays: () => _openScreen(BirthdayScreen(initialClassIds: ids)),
      onMissing: () => _openScreen(AbsenceFollowUpScreen(
          initialClassIds: ids, initialKind: FollowKind.missing)),
      // The class's leaderboards (for a servant they are here, not in
      // المزيد).
      footer: ClassChampionsLinks(
        onPoints: () =>
            _openScreen(ReportsScreen(initialClassIds: {widget.classId})),
        onCommitted: () => _openChampions(data.overview),
      ),
    );
    if (strip.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: strip,
    );
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    await _reload();
  }

  /// "رسالة للأهالي": the families of the active children the filter shows
  /// (all of them, or e.g. only the absent ones once filtered).
  Future<void> _messageFamilies(
    List<Child> shown,
    String classId,
    String className,
  ) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ParentMessagesScreen(
            children: [
              for (final c in shown)
                if (c.isActive) c,
            ],
            classNames: {classId: className},
          ),
        ),
      );

  /// The page's quick actions as one light row of round icons: the class's
  /// Saturdays so far (taking attendance is the «الحضور» tab, or the button on
  /// this Saturday's line), a message to the families, their numbers, and a
  /// new child, the one filled in.
  Widget _actions({
    required bool canMessage,
    required bool canAdd,
    required VoidCallback onMessage,
  }) {
    var i = 0;
    final actions = <Widget>[
      ClassQuickAction(
        icon: Icons.history_rounded,
        label: AppStrings.quickHistory,
        semanticLabel: AppStrings.classAttendanceHistory,
        color: AppColors.navyLight,
        index: i++,
        onTap: _openHistory,
      ),
      if (canMessage)
        ClassQuickAction(
          icon: Icons.forum_rounded,
          label: AppStrings.quickMessage,
          color: AppColors.success,
          index: i++,
          onTap: onMessage,
        ),
      // The families' numbers as a contacts file, for this class.
      ClassQuickAction(
        icon: Icons.contacts_rounded,
        label: AppStrings.quickContacts,
        color: AppColors.gold,
        index: i++,
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ContactsExportScreen(classId: widget.classId),
          ),
        ),
      ),
      if (canAdd)
        ClassQuickAction(
          icon: Icons.person_add_alt_1_rounded,
          label: AppStrings.quickAddChild,
          semanticLabel: AppStrings.addNewChild,
          color: AppColors.success,
          primary: true,
          index: i++,
          onTap: _addChild,
        ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final a in actions) Expanded(child: a)],
    );
  }

  Widget _servants(List<ClassServant> servants, ClassOverview overview) {
    final session = context.read<SessionController>();
    return ClassServantsCard(
      servants: servants,
      currentUserId: session.profile?.id,
      // Only the admin assigns servants (the policies enforce it too).
      onAdd: session.isAdmin && overview.isActive
          ? () => _addServant(overview)
          : null,
    );
  }

  /// «إضافة خادم»: pick a servant for this class, then refresh the page and
  /// the session's classes (a moved servant's own list changes).
  Future<void> _addServant(ClassOverview overview) async {
    final added = await addServantToClass(
      context,
      classId: overview.classId,
      className: overview.className,
    );
    if (!added || !mounted) return;
    await _reload();
    if (mounted) await context.read<SessionController>().refreshClasses();
    if (mounted) context.read<SessionController>().markChanged();
  }
}

/// «أخبار الفصل» | «المخدومين · N»: the two halves of a class page, as one
/// soft pill that slides under the open one.
@visibleForTesting
class ClassSectionSwitch extends StatelessWidget {
  const ClassSectionSwitch({
    super.key,
    required this.about,
    required this.children,
    required this.onChanged,
  });

  final bool about;
  final int children;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    Widget half(String label, bool value) {
      final on = about == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            onTap: on ? null : () => onChanged(value),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: Duration(milliseconds: still ? 0 : 220),
              curve: Curves.easeOut,
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? AppColors.navy : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                  color: on ? Colors.white : AppColors.muted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          // The class's news first: it is what the page opens on.
          half(AppStrings.aboutClass, true),
          half(AppStrings.classChildrenCount(children), false),
        ],
      ),
    );
  }
}

enum _ClassAction { edit, import, archive, delete }

class _Week {
  const _Week(this.date, this.week);

  final DateTime date;
  final ClassWeek week;
}

class _ClassDetail {
  const _ClassDetail({
    required this.overview,
    required this.servants,
    required this.children,
    required this.streaks,
    this.absentIds,
    this.week,
    this.health,
    this.declining = const [],
  });

  /// Children whose attendance is going down.
  final List<ChildTrend> declining;

  /// The class's health score and its parts; null when unknown.
  final ClassHealth? health;


  /// This Saturday for the class; null when unknown or no lesson.
  final _Week? week;

  final Map<String, ChildStreak> streaks;

  /// Who the «محتاج افتقاد» chip shows; null when the runs could not be read.
  final Set<String>? absentIds;

  final ClassOverview overview;
  final List<ClassServant> servants;
  final List<Child> children;
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: alpha),
        ),
      );
}

/// The gold warning pill on the navy header («الفصل ده مالوش خادم»);
/// [onTap] makes it a button.
class _HeroFact extends StatelessWidget {
  const _HeroFact({
    required this.icon,
    required this.text,
    this.onTap,
  });

  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const ink = AppColors.navyDark;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.gold,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: ink),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            const Icon(Icons.add_circle_rounded, size: 16, color: ink),
          ],
        ],
      ),
    );
    if (onTap == null) return pill;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: pill,
      ),
    );
  }
}
