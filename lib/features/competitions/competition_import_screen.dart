import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/celebration.dart';
import '../../core/widgets/date_picker.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/attendance.dart';
import '../../data/models/competition_setup.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_board.dart';
import '../../data/services/competition_import.dart';
import '../../data/services/competition_sheet.dart';
import '../../data/services/file_service.dart';

/// «استيراد من شيت الدرجات»: choose the grades sheet, see what will be saved,
/// say who each unknown name is, then save it all at once.
///
/// Pops with the tab to show: 0 «المسابقات», 1 «الترتيب».
class CompetitionImportScreen extends StatefulWidget {
  const CompetitionImportScreen({
    super.key,
    required this.year,
    this.pick = FileService.pickWorkbook,
  });

  /// The current year.
  final AttendanceYear year;
  final Future<PickedWorkbook?> Function() pick;

  @override
  State<CompetitionImportScreen> createState() =>
      _CompetitionImportScreenState();
}

class _CompetitionImportScreenState extends State<CompetitionImportScreen> {
  static const _repository = CompetitionRepository();

  bool _reading = false;

  /// Something was chosen, so leaving asks first.
  bool _dirty = false;
  SheetImport? _import;
  ({int added, int kept})? _done;

  /// The year as it is on the server now.
  Future<(CompetitionSetup, CompetitionBoard, Set<DateTime>)> _server() async {
    final setup = _repository.setup(widget.year.id);
    final board = _repository.board(widget.year);
    final blocked =
        _repository.blockedSaturdays(widget.year.id, outside: false);
    await Future.wait([setup, board, blocked]);
    return (await setup, await board, await blocked);
  }

  Future<void> _pick() async {
    if (_reading || !Ui.requireOnline(context)) return;
    setState(() => _reading = true);
    try {
      final file = await widget.pick();
      if (file == null) return;
      final sheet = CompetitionSheet.parse(file.bytes);
      final (setup, board, blocked) = await _server();
      if (!mounted) return;
      setState(() {
        _dirty = false;
        _import = SheetImport(
          sheet: sheet,
          matches: matchSheet(sheet, board.children),
          setup: setup,
          board: board,
          blocked: blocked,
          today: AppDateUtils.dateOnly(DateTime.now()),
        );
      });
    } catch (e) {
      if (mounted) Ui.error(context, e);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _change(VoidCallback change) => setState(() {
        _dirty = true;
        change();
      });

  Future<void> _link(SheetMatch match) async {
    final import = _import!;
    final taken = {
      for (final m in import.matches)
        if (!m.skipped) m.childId,
    };
    final child = await showModalBottomSheet<BoardChild>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ChildSheet(
        match: match,
        children: [
          for (final c in import.board.children)
            if (!taken.contains(c.id)) c,
        ],
      ),
    );
    if (child != null && mounted) _change(() => match.childId = child.id);
  }

  Future<void> _pickFirst() async {
    final import = _import!;
    final now = import.first;
    final from = widget.year.startDate;
    final to = widget.year.endDate;
    final picked = await pickDate(
      context: context,
      initialDate: now,
      firstDate: now.isBefore(from) ? now : from,
      lastDate: now.isAfter(to) ? now : to,
      helpText: AppStrings.competitionFirstSaturday,
      selectable: (d) => AppDateUtils.isSameDay(d, now) || import.isFree(d),
    );
    if (picked != null && mounted) _change(() => import.first = picked);
  }

  Future<void> _save() async {
    final import = _import!;
    if (!Ui.requireOnline(context)) return;
    final deleted = import.deleteIds;
    final sure = await Ui.confirm(
      context,
      title: AppStrings.competitionImportTitle,
      message: [
        AppStrings.competitionImportWill(import.newMarks),
        if (deleted.isNotEmpty)
          AppStrings.competitionImportDeletes(deleted.length),
      ].join('\n'),
      confirmLabel: AppStrings.competitionImportConfirm,
      destructive: deleted.isNotEmpty,
    );
    if (!sure || !mounted) return;

    ({int added, int kept})? result;
    final saved = await Ui.runGuarded(context, () async {
      result = await _repository.importMarks(
        yearId: widget.year.id,
        current: import.setup,
        newSetup: import.newSetup,
        deleteIds: deleted,
        marks: import.marks,
      );
    });
    if (!mounted) return;
    if (saved) {
      setState(() {
        _dirty = false;
        _done = result;
      });
      Celebration.show(context);
      return;
    }
    // Someone may have changed the year meanwhile: show it as it is now, with
    // every choice made here.
    try {
      final (setup, board, blocked) = await _server();
      if (!mounted) return;
      setState(() => _import = import.on(setup, board, blocked));
    } catch (_) {
      // What is shown stays; saving again says what is wrong.
    }
  }

  @override
  Widget build(BuildContext context) {
    final import = _import;
    final done = _done;
    return UnsavedChangesGuard(
      dirty: _dirty,
      child: Scaffold(
        appBar: AppBar(title: const Text(AppStrings.competitionImportTitle)),
        body: SafeArea(
          child: done != null
              ? _Done(result: done)
              : import == null
                  ? _start()
                  : _review(import),
        ),
        bottomNavigationBar: done != null || import == null
            ? null
            : SafeArea(
                minimum: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: import.ready ? _save : null,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.done_all_rounded, size: 20),
                      SizedBox(width: 8),
                      Text(AppStrings.competitionImportTitle),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _start() => Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.emoji_events_outlined,
            title: AppStrings.competitionImport,
            body: AppStrings.competitionImportHint,
            action: _reading
                ? const CircularProgressIndicator()
                : FilledButton(
                    onPressed: _pick,
                    child: const Text(AppStrings.competitionImportPick),
                  ),
          ),
        ),
      );

  Widget _review(SheetImport import) {
    final bad = [...import.sheet.bad, ...import.tooHigh];
    final missing = import.missing;
    final differences = import.differences;
    final ask = [
      for (final m in import.matches)
        if (!m.exact) m,
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _summary(import),
        if (ask.isNotEmpty) ...[
          const SizedBox(height: 12),
          SectionCard(
            icon: Icons.person_search_rounded,
            accent: AppColors.warning,
            title: AppStrings.competitionImportUnknown,
            child: Column(
              children: [
                for (final m in ask)
                  SheetNameRow(
                    match: m,
                    childName: import.childName(m.childId),
                    onLink: () => _link(m),
                    onSkip: () => _change(() => m.skipped = true),
                    onClear: () => _change(() => m
                      ..childId = null
                      ..skipped = false),
                  ),
              ],
            ),
          ),
        ],
        if (import.isNewYear) ...[
          const SizedBox(height: 12),
          _dates(import),
          if (import.setup.unstaged.isNotEmpty) ...[
            const SizedBox(height: 12),
            _oldPapers(import),
          ],
        ],
        if (missing.isNotEmpty)
          _list(
            Icons.playlist_remove_rounded,
            AppStrings.competitionImportMissing,
            AppStrings.competitionImportMissingHint,
            [
              for (final p in missing) p.title,
              if (!import.setup.papers.any((p) => p.hasMarks))
                AppStrings.competitionImportStartOver,
            ],
          ),
        if (differences.isNotEmpty)
          _list(
            Icons.compare_arrows_rounded,
            AppStrings.competitionImportDiffer,
            AppStrings.competitionImportDifferHint,
            [
              for (final d in differences)
                AppStrings.competitionImportDifference(
                    d.child.name, d.paper, d.inSheet, d.inApp),
            ],
          ),
        if (bad.isNotEmpty)
          _list(
            Icons.error_outline_rounded,
            AppStrings.competitionImportBad,
            AppStrings.competitionImportBadHint,
            [for (final b in bad) '${b.name} • ${b.paper}: «${b.text}»'],
          ),
        if (import.waiting == 0 &&
            !import.isNewYear &&
            import.newMarks == 0) ...[
          const SizedBox(height: 12),
          const Text(
            AppStrings.competitionImportNothing,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ],
      ],
    );
  }

  Widget _summary(SheetImport import) {
    final exact = import.matches.where((m) => m.exact).length;
    final papers = {
      for (final r in import.sheet.rows) ...r.marks.keys,
    };
    final stages = {for (final (stage, _) in papers) stage};
    return SectionCard(
      icon: Icons.fact_check_outlined,
      title: AppStrings.competitionImportBefore,
      child: Column(
        children: [
          _Fact(
            icon: Icons.assignment_rounded,
            color: AppColors.navy,
            title: AppStrings.marksCountLabel(import.sheet.markCount),
            subtitle: AppStrings.competitionImportIn(
              papers.length,
              stages.length == 1
                  ? import.sheet.stages[stages.single].name
                  : null,
            ),
          ),
          _Fact(
            icon: Icons.how_to_reg_rounded,
            color: AppColors.success,
            title: AppStrings.competitionImportMatched(exact),
            subtitle: AppStrings.competitionImportMatchedHint,
          ),
          if (import.waiting > 0)
            _Fact(
              icon: Icons.person_search_rounded,
              color: AppColors.warning,
              title: AppStrings.competitionImportWaiting(import.waiting),
              subtitle: AppStrings.competitionImportWaitingHint,
            ),
        ],
      ),
    );
  }

  Widget _dates(SheetImport import) {
    final ahead = import.inFuture;
    return SectionCard(
      icon: Icons.event_rounded,
      title: AppStrings.competitionFirstSaturday,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              AppDateUtils.formatWeekdayMonth(import.first),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: _pickFirst,
          ),
          if (ahead != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                AppStrings.competitionImportAhead(
                  ahead.paper.title,
                  AppDateUtils.formatWeekdayMonth(ahead.date),
                ),
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          for (final d in import.dated)
            if (d.graded)
              _line('${d.paper.title}: '
                  '${AppDateUtils.formatWeekdayMonth(d.date)}'),
        ],
      ),
    );
  }

  Widget _oldPapers(SheetImport import) => SectionCard(
        icon: Icons.delete_outline_rounded,
        accent: AppColors.danger,
        title: AppStrings.competitionImportOld,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              AppStrings.competitionImportOldHint,
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            for (final p in import.setup.unstaged)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: !import.keep.contains(p.id),
                title: Text(p.title),
                subtitle: Text(
                  '${AppDateUtils.formatWeekdayMonth(p.date!)} • '
                  '${AppStrings.marksCountLabel(p.marks)}',
                ),
                onChanged: (delete) => _change(() => delete!
                    ? import.keep.remove(p.id)
                    : import.keep.add(p.id!)),
              ),
          ],
        ),
      );

  Widget _line(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text),
      );

  Widget _list(IconData icon, String title, String hint, List<String> lines) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SectionCard(
          icon: icon,
          accent: AppColors.warning,
          title: title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line(hint),
              for (final l in lines) _line(l),
            ],
          ),
        ),
      );
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
      );
}

/// A name of the sheet that isn't in the app as it is written, and what was
/// chosen for it.
class SheetNameRow extends StatelessWidget {
  const SheetNameRow({
    super.key,
    required this.match,
    required this.childName,
    required this.onLink,
    required this.onSkip,
    required this.onClear,
  });

  final SheetMatch match;

  /// Who it was linked to.
  final String? childName;
  final VoidCallback onLink;
  final VoidCallback onSkip;
  final VoidCallback onClear;

  static final _small = FilledButton.styleFrom(
    minimumSize: const Size(52, 40),
    padding: const EdgeInsets.symmetric(horizontal: 12),
  );
  static final _light = _small.copyWith(
    backgroundColor: const WidgetStatePropertyAll(AppColors.navyTint),
    foregroundColor: const WidgetStatePropertyAll(AppColors.muted),
  );

  @override
  Widget build(BuildContext context) {
    final linked = childName;
    final choice = match.skipped
        ? AppStrings.competitionImportSkipped
        : linked == null
            ? null
            : AppStrings.competitionImportLinked(linked);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.navyTint,
            child: Text(
              match.row.name.characters.first,
              style: const TextStyle(
                  color: AppColors.navy, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(match.row.name,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  [match.row.className, if (choice != null) choice].join(' • '),
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (choice != null)
            IconButton(
              tooltip: AppStrings.competitionImportChange,
              onPressed: onClear,
              icon: Icon(
                match.skipped
                    ? Icons.block_rounded
                    : Icons.check_circle_rounded,
                color: match.skipped ? AppColors.muted : AppColors.success,
              ),
            )
          else ...[
            FilledButton(
              style: _small,
              onPressed: onLink,
              child: const Text(AppStrings.competitionImportLink),
            ),
            const SizedBox(width: 6),
            FilledButton(
              style: _light,
              onPressed: onSkip,
              child: const Text(AppStrings.competitionImportSkip),
            ),
          ],
        ],
      ),
    );
  }
}

/// Who a name of the sheet is: the closest first, then the rest of the class.
/// Searching looks in every class.
class _ChildSheet extends StatefulWidget {
  const _ChildSheet({required this.match, required this.children});

  final SheetMatch match;

  /// Without those linked already.
  final List<BoardChild> children;

  @override
  State<_ChildSheet> createState() => _ChildSheetState();
}

class _ChildSheetState extends State<_ChildSheet> {
  String _query = '';

  List<BoardChild> get _shown {
    final q = ArabicSort.key(_query);
    if (q.isNotEmpty) {
      return [
        for (final c in widget.children)
          if (ArabicSort.key(c.name).contains(q)) c,
      ];
    }
    final free = {for (final c in widget.children) c.id};
    final first = [
      for (final c in widget.match.suggestions)
        if (free.contains(c.id)) c,
    ];
    final offered = {for (final c in first) c.id};
    final of = sheetClassKey(widget.match.row.className);
    return [
      ...first,
      for (final c in widget.children)
        if (!offered.contains(c.id) && sheetClassKey(c.className) == of) c,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: AppStrings.logSearchChild,
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text(AppStrings.noResults))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(shown[i].name),
                        subtitle: Text(shown[i].className),
                        onTap: () => Navigator.of(context).pop(shown[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({required this.result});

  final ({int added, int kept}) result;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 42,
                  backgroundColor: AppColors.successTint,
                  child: Icon(Icons.check_rounded,
                      size: 44, color: AppColors.success),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                AppStrings.competitionImportDone,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppStrings.competitionImportAdded(result.added, result.kept),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              const Text(
                AppStrings.competitionImportFromNow,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(0),
                icon: const Icon(Icons.emoji_events_rounded),
                label: const Text(AppStrings.competitionImportOpen),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(1),
                icon: const Icon(Icons.leaderboard_rounded),
                label: const Text(AppStrings.competitionImportRanking),
              ),
            ],
          ),
        ),
      );
}
