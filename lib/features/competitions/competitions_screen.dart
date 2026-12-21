import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/date_cube.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../state/session_controller.dart';
import 'competition_actions.dart';
import 'competition_create_screen.dart';
import 'competition_detail_screen.dart';
import 'competition_export_sheet.dart';
import 'competition_group_screen.dart';
import 'competition_import_screen.dart';
import 'papers_tab.dart';

/// What the page shows: one year, read once.
class _YearData {
  const _YearData({
    required this.years,
    required this.year,
    required this.all,
    required this.blocked,
  });

  /// The years to choose from.
  final List<AttendanceYear> years;
  final AttendanceYear year;
  final YearCompetitions all;

  /// Saturdays no paper can take.
  final Set<DateTime> blocked;
}

/// «المسابقات»: the next جزء, and the year's competitions.
class CompetitionsScreen extends StatefulWidget {
  const CompetitionsScreen({super.key});

  @override
  State<CompetitionsScreen> createState() => _CompetitionsScreenState();
}

class _CompetitionsScreenState extends State<CompetitionsScreen> {
  static const _repository = CompetitionRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<_YearData?>>();

  /// The chosen year; null is the current one.
  String? _yearId;

  /// As last read.
  _YearData? _data;

  /// Null when there is no year at all.
  Future<_YearData?> _load() async {
    final classIds = context.read<SessionController>().competitionClassIds;
    final years = await _repository.yearsWithPapers();
    if (years.isEmpty) return null;
    final year = years.firstWhere(
      (y) => _yearId == null ? y.isCurrent : y.id == _yearId,
      orElse: () => years.first,
    );
    final all = _repository.year(year, classIds: classIds);
    final blocked = _repository.blockedSaturdays(year.id);
    // Together: one after the other is a long wait on a phone.
    await Future.wait([all, blocked]);
    final data = _YearData(
      years: years,
      year: year,
      all: await all,
      blocked: await blocked,
    );
    if (mounted) setState(() => _data = data);
    return data;
  }

  void _chooseYear(AttendanceYear year) {
    setState(() => _yearId = year.id);
    _sectionKey.currentState?.reload();
  }

  void _push(Widget page) => Navigator.of(context)
      .push<void>(MaterialPageRoute<void>(builder: (_) => page));

  void _create(AttendanceYear year) {
    if (Ui.requireOnline(context)) _push(CompetitionCreateScreen(year: year));
  }

  Future<void> _exportOld(List<Competition> papers) async {
    try {
      await exportPapers(context, AppStrings.competitionsUnstaged, papers);
    } catch (e) {
      if (mounted) Ui.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    // أمين الخدمة, خادم عام and a خادم given «المسابقة». Nothing is added to a
    // past year.
    bool canEdit(_YearData? data) =>
        (data?.year.isCurrent ?? false) && session.canManageCompetitions;
    final shown = _data;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.competitions),
        actions: [
          if (canEdit(shown) && session.isAdmin)
            CompetitionMenu(
              items: () => [
                (
                  Icons.upload_file_rounded,
                  AppStrings.competitionImport,
                  () => _push(CompetitionImportScreen(year: shown!.year)),
                ),
              ],
            ),
        ],
      ),
      floatingActionButton: canEdit(shown) && shown!.all.groups.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => _create(shown.year),
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.competitionNew),
            )
          : null,
      body: SafeArea(
        child: AsyncSection<_YearData?>(
          key: _sectionKey,
          load: _load,
          builder: (context, data, _) => data == null
              ? ListView(
                  children: const [
                    SizedBox(height: 60),
                    EmptyState(
                      icon: Icons.emoji_events_outlined,
                      title: AppStrings.competitionsNoYear,
                    ),
                  ],
                )
              : _page(data, canEdit(data)),
        ),
      ),
    );
  }

  Widget _page(_YearData data, bool canEdit) {
    final all = data.all;
    final next = canEdit ? all.next : null;
    final stage = next == null ? null : all.stageOf(next);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (data.years.length > 1) ...[
          _YearChips(
            years: data.years,
            chosen: data.year,
            onChoose: _chooseYear,
          ),
          const SizedBox(height: 12),
        ],
        if (next != null && stage != null) ...[
          _Heading(nextHeading(next.weekDate)),
          _NextPaper(
            paper: next,
            board: all.boardOf(stage.groupId),
            groupName: all.group(stage.groupId)?.name ?? '',
            stage: stage,
            onBreak:
                data.blocked.contains(AppDateUtils.dateOnly(next.weekDate)),
            onMarks: () => _push(CompetitionDetailScreen(competition: next)),
            onPostpone: () => shiftPaper(context, next, later: true),
          ),
          const SizedBox(height: 16),
        ],
        if (all.groups.isNotEmpty)
          const _Heading(AppStrings.competitionsOfYear),
        for (final group in all.groups) ...[
          GroupCard(
            group: group,
            board: all.boardOf(group.id),
            isCurrent: data.year.isCurrent,
            onTap: () =>
                _push(CompetitionGroupScreen(year: data.year, group: group)),
          ),
          const SizedBox(height: 10),
        ],
        if (canEdit && all.groups.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 2, 4, 12),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 18, color: AppColors.muted),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    AppStrings.competitionNewHint,
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ),
              ],
            ),
          ),
        if (all.groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: EmptyState(
              icon: Icons.emoji_events_outlined,
              title: AppStrings.competitionsEmptyYear,
              action: canEdit
                  ? FilledButton.icon(
                      onPressed: () => _create(data.year),
                      icon: const Icon(Icons.add),
                      label: const Text(AppStrings.competitionNew),
                    )
                  : null,
            ),
          ),
        if (all.unstaged.isNotEmpty) _old(data, canEdit),
      ],
    );
  }

  /// Papers from before the competitions had stages.
  Widget _old(_YearData data, bool canEdit) {
    final all = data.all;
    final papers = all.unstaged;
    return SectionCard(
      title: AppStrings.competitionsUnstaged,
      accent: AppColors.muted,
      trailing: IconButton(
        tooltip: AppStrings.competitionExportTitle,
        onPressed: () => _exportOld(papers),
        icon: const Icon(Icons.ios_share_rounded, color: AppColors.muted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            AppStrings.competitionsUnstagedHint,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          for (final p in papers)
            PaperRow(
              key: ValueKey(p.id),
              paper: p,
              handedIn: all.hasMarks(p.id) ? all.handedIn(p.id) : null,
              children: all.children.length,
              onTap: () => openPaper(
                context,
                year: data.year,
                paper: p,
                board: all.boardWith(p),
                canEdit: canEdit,
              ),
            ),
        ],
      ),
    );
  }
}

/// The name over a part of the page.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 18,
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navyDark,
                ),
              ),
            ),
          ],
        ),
      );
}

class _YearChips extends StatelessWidget {
  const _YearChips({
    required this.years,
    required this.chosen,
    required this.onChoose,
  });

  final List<AttendanceYear> years;
  final AttendanceYear chosen;
  final ValueChanged<AttendanceYear> onChoose;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final y in years)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(y.name),
                  selected: y.id == chosen.id,
                  selectedColor: AppColors.navy.withValues(alpha: 0.15),
                  onSelected: (_) => onChoose(y),
                ),
              ),
          ],
        ),
      );
}

/// What the card above says: «جزء النهارده», «جزء مستني درجاته» (its day is
/// gone) or «الجزء الجاي».
String nextHeading(DateTime date) {
  final day = AppDateUtils.dateOnly(date);
  final now = AppDateUtils.dateOnly(DateTime.now());
  if (day == now) return AppStrings.competitionTodayPaper;
  if (day.isBefore(now)) return AppStrings.competitionLatePaper;
  return day == AppDateUtils.nextSaturday(now)
      ? AppStrings.competitionNextSaturday
      : AppStrings.competitionNext;
}

/// A small grey label with an icon: where a جزء is in its مسابقة.
class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.navyTint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppColors.navy),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
      );
}

/// The جزء whose marks come next, one tap away.
class _NextPaper extends StatelessWidget {
  const _NextPaper({
    required this.paper,
    required this.board,
    required this.groupName,
    required this.stage,
    required this.onBreak,
    required this.onMarks,
    required this.onPostpone,
  });

  final Competition paper;

  /// Its مسابقة, for where it is in it.
  final CompetitionBoard board;
  final String groupName;
  final CompetitionStage stage;

  /// Its Saturday became a holiday.
  final bool onBreak;
  final VoidCallback onMarks;
  final VoidCallback onPostpone;

  @override
  Widget build(BuildContext context) {
    final papers = board.papersOf(null);
    final number = papers.indexWhere((p) => p.id == paper.id) + 1;
    final day = AppDateUtils.dateOnly(paper.weekDate);
    final now = AppDateUtils.dateOnly(DateTime.now());
    final today = day == now;
    final late = day.isBefore(now);
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: today
            ? const BorderSide(color: AppColors.coral, width: 1.5)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DateCube(
                  date: paper.weekDate,
                  color: today
                      ? AppColors.coral
                      : late
                          ? AppColors.danger
                          : AppColors.gold,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        paper.title,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      Text(
                        groupName,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.muted),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _Tag(
                            icon: Icons.flag_rounded,
                            text: AppStrings.competitionStageOf(
                                stage.name, board.stages.length),
                          ),
                          if (number > 0)
                            _Tag(
                              icon: Icons.description_outlined,
                              text: AppStrings.competitionPaperOf(
                                  number, papers.length),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (late && !onBreak) ...[
              const SizedBox(height: 10),
              const Text(
                AppStrings.competitionLateHint,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.danger,
                ),
              ),
            ],
            if (onBreak)
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      AppStrings.competitionOnBreak,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onPostpone,
                    icon: const Icon(Icons.event_repeat_rounded, size: 20),
                    label: const Text(AppStrings.postponeWeek),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onMarks,
              icon: const Icon(Icons.edit_note_rounded),
              label: Text(AppStrings.competitionEnterMarksOf(paper.title)),
            ),
          ],
        ),
      ),
    );
  }
}

/// One مسابقة: its name and how much is in it.
class GroupCard extends StatelessWidget {
  const GroupCard({
    super.key,
    required this.group,
    required this.board,
    required this.onTap,
    this.isCurrent = true,
  });

  final CompetitionGroup group;
  final CompetitionBoard board;
  final VoidCallback onTap;

  /// A past year says nothing of where it is now.
  final bool isCurrent;

  /// «دلوقتي: المرحلة التانية», «خلصت» or «لسه ما بدأتش».
  (String, Color)? get _state {
    final total = board.papersOf(null).length;
    if (total == 0) return null;
    final held = board.countedIn(null).length;
    final next = board.next;
    if (next == null) {
      return held == 0
          ? null
          : (AppStrings.competitionFinished, AppColors.success);
    }
    if (!isCurrent) return null;
    if (held == 0) return (AppStrings.competitionNotStarted, AppColors.muted);
    final stage = board.stages.where((s) => s.id == next.stageId).firstOrNull;
    return stage == null
        ? null
        : (AppStrings.competitionNowIn(stage.name), AppColors.navyLight);
  }

  @override
  Widget build(BuildContext context) {
    final total = board.papersOf(null).length;
    final held = board.countedIn(null).length;
    final state = _state;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.goldTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.emoji_events_rounded,
                    color: AppColors.gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    if (state != null)
                      Text(
                        state.$1,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.readable(state.$2),
                        ),
                      ),
                    if (total > 0) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: held / total,
                          minHeight: 6,
                          color: AppColors.gold,
                          backgroundColor:
                              AppColors.navy.withValues(alpha: 0.08),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      [
                        if (total > 0)
                          AppStrings.competitionMarkedOf(held, total),
                        AppStrings.stagesCountLabel(board.stages.length),
                        if (total == 0) AppStrings.papersCountLabel(0),
                      ].join(' • '),
                      style:
                          const TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
