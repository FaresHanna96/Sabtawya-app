import 'package:flutter/material.dart';
import '../../core/utils/phone.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/whatsapp.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/whatsapp_icon.dart';
import '../../data/models/child.dart';
import '../../data/models/reports.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/follow_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../state/session_controller.dart';
import 'child_profile_screen.dart';
import 'declining_attendance_screen.dart';
import 'follow_servant_widgets.dart';
import 'follow_up_call.dart';

/// The absent children split for one list: those to follow up (absent for a
/// while, then last Saturday only) and those already contacted. Worst first.
/// Every child is in exactly one group.
({List<ChildStreak> long, List<ChildStreak> lastWeek, List<ChildStreak> done})
    followSections(Iterable<ChildStreak> absent, Map<String, Child> children) {
  final sorted = absent.where((s) => s.absentStreak >= 1).toList()
    ..sort((a, b) {
      final byRun = b.absentStreak.compareTo(a.absentStreak);
      return byRun != 0 ? byRun : a.childName.compareTo(b.childName);
    });
  bool todo(ChildStreak s) => needsFollowUp(s, children[s.childId]);
  return (
    long: [
      for (final s in sorted)
        if (todo(s) && s.absentStreak >= 2) s,
    ],
    lastWeek: [
      for (final s in sorted)
        if (todo(s) && s.absentStreak == 1) s,
    ],
    done: [
      for (final s in sorted)
        if (!todo(s)) s,
    ],
  );
}

/// Where «يلا نفتقدهم» opens: my list when a child of mine there still needs a
/// call, else the children nobody follows when one of them does, else the
/// whole class.
@visibleForTesting
String? noticeScope({
  required String? me,
  required Set<String> classIds,
  required List<ChildStreak> streaks,
  required Map<String, Child> children,
  required List<FollowServant> servants,
}) {
  final open = [
    for (final s in streaks)
      if (s.absentStreak >= 1 &&
          (classIds.isEmpty || classIds.contains(s.classId)) &&
          !isFollowedUp(s, children[s.childId]))
        children[s.childId],
  ];
  if (me != null && open.any((c) => inFollowScope(c, servants, me))) return me;
  if (open.any((c) => inFollowScope(c, servants, followUnassignedScope))) {
    return followUnassignedScope;
  }
  return null;
}

/// «افتقاد الاسبوع دا»: one list of a servant's children (or the whole class),
/// absent ones on top with call, WhatsApp and "تم الافتقاد" on each card.
class AbsenceFollowUpScreen extends StatefulWidget {
  const AbsenceFollowUpScreen({
    super.key,
    this.initialClassIds = const <String>{},
    this.allClasses = false,
    this.initialScope,
    this.openOnAbsent = false,
  });

  /// Opened from «يلا نفتقدهم»: start on the list that holds the children it
  /// named (mine, then those nobody follows), not an empty list of mine.
  final bool openOnAbsent;

  /// Whose list to open on (a servant's id or [followUnassignedScope]). Null:
  /// mine when children are given to me, otherwise everyone.
  final String? initialScope;

  /// Start on every class even for someone who normally starts on their own
  /// (a reminder about the whole service).
  final bool allClasses;

  /// Opened from a class page: only that class to begin with (empty = all).
  final Set<String> initialClassIds;

  @override
  State<AbsenceFollowUpScreen> createState() => _AbsenceFollowUpScreenState();
}

class _AbsenceFollowUpScreenState extends State<AbsenceFollowUpScreen> {
  @override
  void initState() {
    super.initState();
    _classIds = widget.initialClassIds.isNotEmpty || widget.allClasses
        ? {...widget.initialClassIds}
        : context.read<SessionController>().defaultClassFilter;
    _scope = widget.initialScope;
  }

  static const _reports = ReportRepository();
  static const _children = ChildRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<_Data>>();

  Set<String> _classIds = <String>{};

  /// Whose list: null the whole class, a servant's id, or
  /// [followUnassignedScope].
  String? _scope;
  bool _scopePicked = false;
  bool _showDone = false;
  bool _showPresent = false;

  Future<_Data> _load() async {
    final session = context.read<SessionController>();
    final yearId = session.currentYear?.id;
    if (yearId == null) return const _Data([], {}, [], {});
    final (streaks, children) = await (
      _reports.streaks(yearId: yearId, minAbsent: 1, minPresent: 999),
      _children.all(includeInactive: false),
    ).wait;
    final servants = await const FollowRepository().servantsOrNone({
      for (final c in children) c.classId,
    });
    // Open on my own list, once, when there is one.
    if (mounted && !_scopePicked) {
      _scopePicked = true;
      final me = session.profile?.id;
      if (widget.initialScope == null &&
          !widget.allClasses &&
          me != null &&
          children.any((c) => c.followServantId == me)) {
        _scope = me;
      }
      if (widget.openOnAbsent && widget.initialScope == null) {
        _scope = noticeScope(
          me: me,
          classIds: _classIds,
          streaks: streaks,
          children: {for (final c in children) c.id: c},
          servants: servants,
        );
      }
    }
    // Names are extra: offline or refused, the card just leaves them out.
    var by = const <String, String>{};
    try {
      by = await _children.lastRecorders([
        for (final c in children)
          if (lastVisitOf(c) != null) c.id,
      ]);
    } catch (_) {}
    return _Data(
      streaks.where((s) => s.absentStreak >= 1).toList(),
      {for (final c in children) c.id: c},
      servants,
      by,
    );
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _markFollowedUp(
      String childId, String name, int absent, Child? child) async {
    final saved = await logFollowUp(
      context,
      childId: childId,
      childName: name,
      absentStreak: absent,
      child: child,
    );
    if (saved) await _reload();
  }

  Future<void> _open(String childId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChildProfileScreen(childId: childId),
      ),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final classes = session.visibleClasses;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.followThisWeek),
        actions: [
          IconButton(
            tooltip: AppStrings.decliningAttendance,
            icon: const Icon(Icons.trending_down_rounded),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const DecliningAttendanceScreen(),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: AsyncSection<_Data>(
          key: _sectionKey,
          load: _load,
          loading: const SkeletonList(),
          builder: (context, data, _) => _list(context, session, classes, data),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, SessionController session,
      List<Object?> classes, _Data data) {
    final names = <String, String>{
      for (final c in session.visibleClasses) c.classId: c.className,
    };
    bool inClasses(String classId) =>
        _classIds.isEmpty || _classIds.contains(classId);
    final servants = [
      for (final f in data.servants)
        if (inClasses(f.classId)) f,
    ];
    final absent = [
      for (final s in data.streaks)
        if (inClasses(s.classId)) s,
    ];
    final absentIds = {for (final s in data.streaks) s.childId};
    final present = [
      for (final c in data.children.values)
        if (names.containsKey(c.classId) &&
            inClasses(c.classId) &&
            !absentIds.contains(c.id))
          c,
    ]..sort((a, b) => a.fullName.compareTo(b.fullName));
    // A list that no longer exists (another class picked) is dropped.
    final scope = (_scope == followUnassignedScope && servants.isNotEmpty) ||
            servants.any((f) => f.id == _scope)
        ? _scope
        : null;
    bool inScope(Child? c) => inFollowScope(c, data.servants, scope);

    final groups = followSections(
      absent.where((s) => inScope(data.children[s.childId])),
      data.children,
    );
    // Who came is not in anyone's weekly list: only under «الفصل كله».
    final presentHere = scope == null ? present : const <Child>[];
    final toDo = groups.long.length + groups.lastWeek.length;
    final total = toDo + groups.done.length;
    final several =
        _classIds.length > 1 || (_classIds.isEmpty && names.length > 1);

    Widget card({
      required String childId,
      required String name,
      required String classId,
      ChildStreak? streak,
    }) {
      final child = data.children[childId];
      final hasServants = data.servants.any((f) => f.classId == classId);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: FollowCard(
          key: ValueKey(childId),
          name: name,
          child: child,
          streak: streak,
          recordedBy: data.recorders[childId],
          details: [
            if (several) names[classId] ?? streak?.className ?? '',
            if (scope == null && hasServants && streak != null)
              followerOf(child, data.servants)?.name ?? AppStrings.followNone,
          ],
          // Only whoever may log a visit for this child.
          onFollowedUp: session.canEditChildren(classId)
              ? () => _markFollowedUp(
                  childId, name, streak?.absentStreak ?? 0, child)
              : null,
          // This week's split is of the absentees only.
          onMove: child != null &&
                  streak != null &&
                  hasServants &&
                  canAssignFollow(session, classId)
                  ? () async {
                      if (await changeFollowServant(context,
                          child: child, servants: data.servants)) {
                        await _reload();
                      }
                    }
                  : null,
          onOpen: () => _open(childId),
        ),
      );
    }

    Widget absentCard(ChildStreak s) => card(
        childId: s.childId, name: s.childName, classId: s.classId, streak: s);

    Widget title(String text, {Color? color}) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: Text(text,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800, color: color)),
        );

    Widget fold(String text, bool open, VoidCallback toggle) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: Text(text,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted)),
          trailing: Icon(
              open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
          onTap: toggle,
        );

    final items = <Widget>[
      if (servants.isNotEmpty)
        FollowScopeChips(
          chips: followChips(
            servants: servants,
            children: [
              for (final s in absent) data.children[s.childId],
            ],
            me: session.profile?.id,
          ),
          selected: scope,
          onSelected: (v) => setState(() => _scope = v),
        ),
      if (classes.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: ClassFilterChips(
            classes: [
              for (final c in session.visibleClasses)
                ClassFilterOption(id: c.classId, name: c.className),
            ],
            selectedIds: _classIds,
            onChanged: (ids) => setState(() => _classIds = ids),
          ),
        ),
      if (total > 0)
        FollowUpProgressStrip(done: groups.done.length, total: total),
      if (total == 0 && presentHere.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 32),
          child: absent.isNotEmpty || present.isNotEmpty
              ? const EmptyState(
                  icon: Icons.volunteer_activism_outlined,
                  title: AppStrings.followEmptyHere,
                  body: AppStrings.followEmptyHereBody,
                )
              : const EmptyState(
                  icon: Icons.volunteer_activism_outlined,
                  title: AppStrings.noAbsences,
                  body: AppStrings.noAbsencesBody,
                ),
        )
      else if (total == 0)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: EmptyState(
            icon: Icons.volunteer_activism_outlined,
            title: AppStrings.noAbsences,
            body: AppStrings.noAbsencesBody,
          ),
        ),
      if (groups.long.isNotEmpty) ...[
        title('${AppStrings.followLongAbsent} (${groups.long.length})',
            color: AppColors.danger),
        for (final s in groups.long) absentCard(s),
      ],
      if (groups.lastWeek.isNotEmpty) ...[
        title('${AppStrings.followLastSaturday} (${groups.lastWeek.length})'),
        for (final s in groups.lastWeek) absentCard(s),
      ],
      if (groups.done.isNotEmpty) ...[
        fold('${AppStrings.followDone} (${groups.done.length})', _showDone,
            () => setState(() => _showDone = !_showDone)),
        if (_showDone)
          for (final s in groups.done) absentCard(s),
      ],
      if (presentHere.isNotEmpty) ...[
        fold('${AppStrings.followPresent} (${presentHere.length})',
            _showPresent, () => setState(() => _showPresent = !_showPresent)),
        if (_showPresent)
          for (final c in presentHere)
            card(childId: c.id, name: c.fullName, classId: c.classId),
      ],
    ];

    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: items.length,
      itemBuilder: (_, i) => items[i],
    );
  }
}

/// The last phone or home visit of [child], whichever is newer.
DateTime? lastVisitOf(Child? child) {
  final a = child?.lastPhoneVisitDate;
  final b = child?.lastHomeVisitDate;
  if (a == null) return b;
  if (b == null) return a;
  return a.isAfter(b) ? a : b;
}

/// Followed up already: someone visited after the last time they came, and
/// this week. The list starts over every Saturday (the session day), so a
/// child who keeps missing is called again each week.
bool isFollowedUp(ChildStreak s, Child? child, {DateTime? now}) {
  final visit = lastVisitOf(child);
  if (visit == null) return false;
  final weekStart = AppDateUtils.lastSaturday(now ?? DateTime.now());
  if (visit.isBefore(weekStart)) return false;
  final lastPresent = s.lastPresentDate;
  return lastPresent == null || !visit.isBefore(lastPresent);
}

/// Still to follow up: absent for a Saturday or more, and nobody has visited
/// since. The one rule behind the home strip, the badge on المزيد, the class
/// page and this screen's lists.
bool needsFollowUp(ChildStreak s, Child? child) =>
    s.absentStreak >= 1 && !isFollowedUp(s, child);

/// "اتفتقد 2 من 4 النهارده" with a bar that fills as cards are done.
@visibleForTesting
class FollowUpProgressStrip extends StatelessWidget {
  const FollowUpProgressStrip(
      {super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : done / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppStrings.followedUpProgress(done, total),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: ratio),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 7,
                color: AppColors.success,
                backgroundColor: AppColors.navy.withValues(alpha: 0.08),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Data {
  const _Data(this.streaks, this.children, this.servants, this.recorders);

  /// Child id → who recorded the newest call or visit.
  final Map<String, String> recorders;

  final List<FollowServant> servants;

  final List<ChildStreak> streaks;
  final Map<String, Child> children;
}

/// One child: name, how long they were away, and the actions right on it.
class FollowCard extends StatelessWidget {
  const FollowCard({
    super.key,
    required this.name,
    required this.child,
    required this.onFollowedUp,
    required this.onOpen,
    this.streak,
    this.recordedBy,
    this.details = const [],
    this.onMove,
  });

  final String name;
  final Child? child;

  /// Null for a child who is not absent.
  final ChildStreak? streak;

  /// Who recorded the newest call or visit.
  final String? recordedBy;

  /// Extra words under the name (class, who follows).
  final List<String> details;
  final VoidCallback? onFollowedUp;
  final VoidCallback? onMove;
  final VoidCallback onOpen;

  /// Call and WhatsApp: as tall as «تم الافتقاد», still easy to hit.
  static final _small = IconButton.styleFrom(
    minimumSize: const Size(52, 38),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
  );

  @override
  Widget build(BuildContext context) {
    final run = streak?.absentStreak ?? 0;
    final lastPresent = streak?.lastPresentDate;
    final visit = lastVisitOf(child);
    final followed = streak != null && isFollowedUp(streak!, child);
    final phone = callNumberFor(child);
    final whatsapp = WhatsApp.numberFor(child);
    final badge = run >= 4 ? AppColors.danger : AppColors.coral;
    final line = [
      ...details,
      if (lastPresent != null)
        '${AppStrings.lastPresent} ${AppDateUtils.formatDate(lastPresent)}',
    ].join(' • ');

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        if (line.isNotEmpty)
                          Text(line,
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                        // Nothing to chase for a child who was not absent
                        // and was never contacted.
                        if (run > 0 || visit != null)
                          Text(
                            followed
                                ? [
                                    '✓ ${AppStrings.followedUpOn} '
                                        '${AppDateUtils.formatDate(visit!)}',
                                    if (recordedBy != null)
                                      AppStrings.visitBy(recordedBy!),
                                  ].join('\n')
                                : [
                                    if (run > 0) AppStrings.notFollowedUp,
                                    // An older contact: not for this absence.
                                    if (visit != null)
                                      '${AppStrings.followLastContact} '
                                          '${AppDateUtils.formatDate(visit)}',
                                  ].join(' • '),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: followed
                                  ? AppColors.success
                                  : run > 0
                                      ? AppColors.danger
                                      : AppColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (run >= 2)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: badge.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(AppStrings.followSaturdays(run),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.readable(badge))),
                    ),
                  if (onMove != null)
                    IconButton(
                      tooltip: AppStrings.followPick,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.more_vert_rounded),
                      onPressed: onMove,
                    ),
                ],
              ),
              // Recording is the big button; calling sits right beside it.
              if (onFollowedUp != null ||
                  phone != null ||
                  whatsapp != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (onFollowedUp != null && followed)
                      // Done: a quiet button, so it does not look still to do.
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.success,
                            minimumSize: const Size(0, 38),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.standard,
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const FittedBox(
                              child: Text(AppStrings.followAgain)),
                          onPressed: onFollowedUp,
                        ),
                      )
                    else if (onFollowedUp != null)
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.success,
                            minimumSize: const Size(0, 38),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.standard,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: const Icon(Icons.task_alt_rounded, size: 18),
                          label: const FittedBox(
                              child: Text(AppStrings.markFollowedUp)),
                          onPressed: onFollowedUp,
                        ),
                      )
                    else
                      const Spacer(),
                    if (phone != null) ...[
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: AppStrings.call,
                        style: _small,
                        icon: const Icon(Icons.call_rounded, size: 19),
                        color: AppColors.success,
                        onPressed: () => callNumber(phone),
                      ),
                    ],
                    if (whatsapp != null) ...[
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: AppStrings.whatsapp,
                        style: _small,
                        icon: const WhatsAppIcon(size: 19),
                        onPressed: () => launchUrl(
                          WhatsApp.link(
                            whatsapp,
                            // The absence message only fits an absent child.
                            run > 0
                                ? WhatsApp.absenceMessage(
                                    childName: name,
                                    servantName: context
                                        .read<SessionController>()
                                        .displayName,
                                    absent: run,
                                  )
                                : WhatsApp.greeting(
                                    childName: name,
                                    servantName: context
                                        .read<SessionController>()
                                        .displayName,
                                  ),
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
