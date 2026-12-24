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
import 'ask_family.dart';
import 'asked_log.dart';
import 'child_form_screen.dart';
import 'follow_servant_widgets.dart';
import 'follow_up_call.dart';
import 'missing_info.dart';
import 'missing_info_screen.dart';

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

/// What «متابعة المخدومين» lists: everyone needing something, or one kind.
enum FollowKind { all, absent, declining, missing }

/// «متابعة المخدومين»: every child who needs something, once each, with all of
/// it on the card: how long they were away (and the افتقاد actions), attendance
/// going down, and what is missing from their record. Absent children follow
/// this week's split (the servant chips); the rest are the whole class's.
class AbsenceFollowUpScreen extends StatefulWidget {
  const AbsenceFollowUpScreen({
    super.key,
    this.initialClassIds = const <String>{},
    this.allClasses = false,
    this.initialScope,
    this.openOnAbsent = false,
    this.initialKind = FollowKind.all,
  });

  /// Which list to open on (the tile that is picked).
  final FollowKind initialKind;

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
    _kind = widget.initialKind;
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
  FollowKind _kind = FollowKind.all;

  /// Under «بيانات ناقصة»: the field looked for (null: any); the birthday first.
  MissingField? _field = MissingField.birthDate;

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
      final absentFirst = _kind == FollowKind.all || _kind == FollowKind.absent;
      if (absentFirst &&
          widget.initialScope == null &&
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
    // The rest is extra: offline or refused, the cards just leave it out.
    var by = const <String, String>{};
    try {
      by = await _children.lastRecorders([
        for (final c in children)
          if (lastVisitOf(c) != null) c.id,
      ]);
    } catch (_) {}
    var declining = const <ChildTrend>[];
    try {
      declining = await _reports.decliningChildren(yearId: yearId);
    } catch (_) {}
    var asked = const <String, DateTime>{};
    try {
      asked = await AskedLog.instance.all();
    } catch (_) {}
    return _Data(
      streaks.where((s) => s.absentStreak >= 1).toList(),
      {for (final c in children) c.id: c},
      servants,
      by,
      declining: declining,
      asked: asked,
    );
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _markFollowedUp(String childId, String name, int absent) async {
    final saved = await logFollowUp(
      context,
      childId: childId,
      childName: name,
      absentStreak: absent,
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

  /// Fill the gaps in: the form for whoever may edit, else the profile.
  Future<void> _fill(Child child) async {
    final session = context.read<SessionController>();
    final Widget screen = session.canEditChildren(child.classId)
        ? ChildFormScreen(child: child)
        : ChildProfileScreen(childId: child.id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    await _reload();
  }

  void _pickKind(FollowKind kind) => setState(() {
        _kind = _kind == kind ? FollowKind.all : kind;
        // Only absences are split between servants.
        if (_kind == FollowKind.declining || _kind == FollowKind.missing) {
          _scope = null;
        }
      });

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final classes = session.visibleClasses;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.followKidsTitle)),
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
    // The class's children on this screen, by name.
    final active = [
      for (final c in data.children.values)
        if (names.containsKey(c.classId) && inClasses(c.classId)) c,
    ]..sort((a, b) => a.fullName.compareTo(b.fullName));
    final present = [
      for (final c in active)
        if (!absentIds.contains(c.id)) c,
    ];
    // A list that no longer exists (another class picked) is dropped.
    final scope = (_scope == followUnassignedScope && servants.isNotEmpty) ||
            servants.any((f) => f.id == _scope)
        ? _scope
        : null;
    bool inScope(Child? c) => inFollowScope(c, data.servants, scope);
    // Only absences are split; the rest shows under «الفصل كله».
    final everyone = scope == null;

    final groups = followSections(
      absent.where((s) => inScope(data.children[s.childId])),
      data.children,
    );
    final toDo = groups.long.length + groups.lastWeek.length;
    final total = toDo + groups.done.length;
    final todoIds = {
      for (final s in [...groups.long, ...groups.lastWeek]) s.childId,
    };
    final trends = <String, ChildTrend>{
      for (final t in data.declining)
        if (inClasses(t.classId) && data.children.containsKey(t.childId))
          t.childId: t,
    };
    final declining = [
      for (final c in active)
        if (trends.containsKey(c.id)) c,
    ]..sort((a, b) => trends[b.id]!.drop.compareTo(trends[a.id]!.drop));
    final missingAny = MissingInfo.filter(active, null);
    final counts = MissingInfo.counts(active);
    final several =
        _classIds.length > 1 || (_classIds.isEmpty && names.length > 1);
    final showAbsent = _kind == FollowKind.all || _kind == FollowKind.absent;
    final me = session.profile?.id;

    Widget card({
      required String childId,
      required String name,
      required String classId,
      ChildStreak? streak,
      bool fill = false,
    }) {
      final child = data.children[childId];
      final hasServants = data.servants.any((f) => f.classId == classId);
      final gaps =
          child == null ? const <MissingField>[] : MissingInfo.of(child);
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
          ],
          trend: trends[childId],
          missing: gaps,
          askedAt: data.asked[childId],
          // Who follows an absent child this week, on the whole class's list.
          follower: streak != null && scope == null && hasServants
              ? (followerOf(child, data.servants)?.name ??
                  AppStrings.followNone)
              : null,
          // Only whoever may log a visit for this child.
          onFollowedUp: !fill && session.canEditChildren(classId)
              ? () => _markFollowedUp(childId, name, streak?.absentStreak ?? 0)
              : null,
          onFill: fill && child != null ? () => _fill(child) : null,
          onAskFamily: child != null && gaps.isNotEmpty
              ? () async {
                  final opened = await askFamilyOnWhatsApp(context, child,
                      servantName: session.displayName);
                  if (opened) await _reload();
                }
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
    Widget childCard(Child c, {bool fill = false}) =>
        card(childId: c.id, name: c.fullName, classId: c.classId, fill: fill);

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

    // What each list holds below the absences; in «الكل» a child shows once.
    final decliningShown = switch (_kind) {
      FollowKind.declining => declining,
      FollowKind.all when everyone => [
          for (final c in declining)
            if (!todoIds.contains(c.id)) c,
        ],
      _ => const <Child>[],
    };
    final missingShown = switch (_kind) {
      FollowKind.missing => MissingInfo.filter(active, _field),
      FollowKind.all when everyone => [
          for (final c in missingAny)
            if (!todoIds.contains(c.id) && !trends.containsKey(c.id)) c,
        ],
      _ => const <Child>[],
    };
    final presentHere =
        _kind == FollowKind.absent && everyone ? present : const <Child>[];
    final nothing = (!showAbsent || total == 0) &&
        decliningShown.isEmpty &&
        missingShown.isEmpty &&
        presentHere.isEmpty;

    final items = <Widget>[
      FollowKindTiles(
        absent: absent
            .where((s) =>
                inScope(data.children[s.childId]) &&
                needsFollowUp(s, data.children[s.childId]))
            .length,
        declining: declining.length,
        missing: missingAny.length,
        selected: _kind,
        onSelected: _pickKind,
      ),
      if (servants.isNotEmpty && showAbsent)
        FollowScopeChips(
          chips: followChips(
            servants: servants,
            children: [
              for (final s in absent) data.children[s.childId],
            ],
            me: me,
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
      if (_kind == FollowKind.missing) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: MissingProgress(
            field: _field,
            total: active.length,
            missing: _field == null ? missingAny.length : counts[_field]!,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: MissingFieldChips(
            counts: counts,
            anyMissing: missingAny.length,
            selected: _field,
            onSelected: (f) => setState(() => _field = f),
          ),
        ),
      ],
      if (showAbsent && total > 0)
        FollowUpProgressStrip(done: groups.done.length, total: total),
      if (nothing)
        Padding(
          padding: const EdgeInsets.only(top: 32),
          child: switch (_kind) {
            FollowKind.missing => EmptyState(
                icon: Icons.check_circle_outline_rounded,
                title: AppStrings.missingNone,
                body: _field == null
                    ? AppStrings.missingNoneAny
                    : AppStrings.missingNoneField(_field!.label),
              ),
            FollowKind.declining => const EmptyState(
                icon: Icons.trending_up_rounded,
                title: AppStrings.decliningEmpty,
                body: AppStrings.decliningEmptyBody,
              ),
            _ when !everyone => const EmptyState(
                icon: Icons.volunteer_activism_outlined,
                title: AppStrings.followEmptyHere,
                body: AppStrings.followEmptyHereBody,
              ),
            _ => const EmptyState(
                icon: Icons.volunteer_activism_outlined,
                title: AppStrings.noAbsences,
                body: AppStrings.noAbsencesBody,
              ),
          },
        ),
      if (showAbsent && groups.long.isNotEmpty) ...[
        title('${AppStrings.followLongAbsent} (${groups.long.length})',
            color: AppColors.danger),
        for (final s in groups.long) absentCard(s),
      ],
      if (showAbsent && groups.lastWeek.isNotEmpty) ...[
        title('${AppStrings.followLastSaturday} (${groups.lastWeek.length})'),
        for (final s in groups.lastWeek) absentCard(s),
      ],
      if (decliningShown.isNotEmpty) ...[
        title('${AppStrings.followDecliningTitle} (${decliningShown.length})',
            color: AppColors.goldText),
        for (final c in decliningShown) childCard(c),
      ],
      if (missingShown.isNotEmpty) ...[
        title('${AppStrings.followMissingTitle} (${missingShown.length})',
            color: AppColors.navy),
        for (final c in missingShown) childCard(c, fill: true),
      ],
      if (showAbsent && groups.done.isNotEmpty) ...[
        fold('${AppStrings.followDone} (${groups.done.length})', _showDone,
            () => setState(() => _showDone = !_showDone)),
        if (_showDone)
          for (final s in groups.done) absentCard(s),
      ],
      if (presentHere.isNotEmpty) ...[
        fold('${AppStrings.followPresent} (${presentHere.length})',
            _showPresent, () => setState(() => _showPresent = !_showPresent)),
        if (_showPresent)
          for (final c in presentHere) childCard(c),
      ],
    ];

    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: items.length,
      itemBuilder: (_, i) => items[i],
    );
  }
}

/// The three counts on top of «متابعة المخدومين», each a filter; tapping the
/// picked one again shows everything.
class FollowKindTiles extends StatelessWidget {
  const FollowKindTiles({
    super.key,
    required this.absent,
    required this.declining,
    required this.missing,
    required this.selected,
    required this.onSelected,
  });

  final int absent;
  final int declining;
  final int missing;
  final FollowKind selected;
  final ValueChanged<FollowKind> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget tile(FollowKind kind, int count, String label, Color color) {
      final on = selected == kind;
      final fg = AppColors.readable(color);
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: Material(
            color: color.withValues(alpha: 0.13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: on ? fg : Colors.transparent, width: 2),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onSelected(kind),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('$count',
                          style: TextStyle(
                              fontSize: 22,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              color: fg)),
                      FittedBox(
                        child: Text(label,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: fg)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              tile(FollowKind.absent, absent, AppStrings.kindAbsent,
                  AppColors.coral),
              const SizedBox(width: 8),
              tile(FollowKind.declining, declining, AppStrings.kindDeclining,
                  AppColors.gold),
              const SizedBox(width: 8),
              tile(FollowKind.missing, missing, AppStrings.missingInfoTitle,
                  AppColors.navy),
            ],
          ),
        ],
      ),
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
  const _Data(this.streaks, this.children, this.servants, this.recorders,
      {this.declining = const [], this.asked = const {}});

  /// Children whose attendance is going down.
  final List<ChildTrend> declining;

  /// When each family was asked for missing info, on this phone.
  final Map<String, DateTime> asked;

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
    this.trend,
    this.missing = const [],
    this.askedAt,
    this.follower,
    this.onFill,
    this.onAskFamily,
  });

  /// Attendance going down, when it is.
  final ChildTrend? trend;

  /// What the record is missing.
  final List<MissingField> missing;

  /// When the family was asked for it (on this phone).
  final DateTime? askedAt;

  /// Who follows this absent child this week («من غير خادم» when nobody).
  final String? follower;

  /// «كمّل البيانات» in place of «تم الافتقاد».
  final VoidCallback? onFill;

  /// WhatsApp asks the family for what is missing (when not absent).
  final VoidCallback? onAskFamily;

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
    final chips = <Widget>[
      if (trend != null)
        _InfoChip(
            AppStrings.decliningChip(trend!.previousRate, trend!.recentRate),
            AppColors.gold),
      for (final f in missing)
        _InfoChip(AppStrings.missingChip(f.label),
            f == MissingField.birthDate ? AppColors.danger : AppColors.muted,
            strong: f == MissingField.birthDate),
      if (follower != null)
        _InfoChip(
            follower == AppStrings.followNone
                ? AppStrings.followNone
                : AppStrings.followByChip(follower!),
            follower == AppStrings.followNone
                ? AppColors.danger
                : AppColors.navy),
    ];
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
                        if (chips.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Wrap(
                                spacing: 5, runSpacing: 5, children: chips),
                          ),
                        if (askedAt != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '✓ ${AppStrings.askedAlready(AskedLog.daysAgo(askedAt, DateTime.now())!)}',
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success),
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
                  onFill != null ||
                  phone != null ||
                  whatsapp != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (onFill != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 38),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.standard,
                          ),
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label:
                              const FittedBox(child: Text(AppStrings.fillInfo)),
                          onPressed: onFill,
                        ),
                      )
                    else if (onFollowedUp != null && followed)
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
                          // Not absent: a check-in call, not a افتقاد.
                          label: FittedBox(
                              child: Text(run > 0
                                  ? AppStrings.markFollowedUp
                                  : AppStrings.checkedOn)),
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
                        onPressed: run == 0 && onAskFamily != null
                            ? onAskFamily
                            : () => launchUrl(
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

/// A small label on a card: attendance going down, a missing field, who follows.
class _InfoChip extends StatelessWidget {
  const _InfoChip(this.text, this.color, {this.strong = false});

  final String text;
  final Color color;
  final bool strong;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w700,
            color: AppColors.readable(color),
          ),
        ),
      );
}
