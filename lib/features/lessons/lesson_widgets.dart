import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'lesson_materials_sheet.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import 'break_style.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/models/attendance.dart';
import '../../data/models/lesson.dart';
import '../../data/repositories/lesson_repository.dart';
import '../../data/repositories/servant_activity_repository.dart';
import '../../state/session_controller.dart';
import '../servant_activities/lesson_prep_screen.dart';

/// The grades of the classes this person serves (not the grades they browse).
Set<int> ownGradesOf(SessionController session) => {
      for (final c in session.myClasses)
        if (LessonProgramme.gradeOf(c.className) case final g?) g,
    };

/// Opens the lesson prep for [grade]'s class on [date]: the Saturday's session
/// of that class, where the servant uploads the prep.
Future<void> openLessonPrepFor(
  BuildContext context, {
  required int grade,
  required DateTime date,
}) async {
  final session = context.read<SessionController>();
  final classIds = [
    for (final c in session.myClasses)
      if (LessonProgramme.gradeOf(c.className) == grade) c.classId,
  ];
  final iso = AppDateUtils.toIsoDate(date);
  try {
    final sessions =
        await const ServantActivityRepository().sessionsForClasses(
      classIds,
      yearId: session.currentYear?.id,
    );
    AttendanceSession? match;
    for (final s in sessions) {
      if (classIds.contains(s.classId) &&
          AppDateUtils.toIsoDate(s.sessionDate) == iso) {
        match = s;
        break;
      }
    }
    if (!context.mounted) return;
    final found = match;
    if (found == null) {
      Ui.info(context, AppStrings.noSessionForLesson);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LessonPrepScreen(
          sessionId: found.id,
          sessionDate: found.sessionDate,
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) Ui.error(context, e);
  }
}

/// The grades whose lessons a person prepares: their classes' grades, or all
/// four for أمين الخدمة and خادم عام (who serve every class).
List<int> gradesFor(SessionController session) {
  final grades = <int>{
    for (final c in session.myClasses)
      if (LessonProgramme.gradeOf(c.className) != null)
        LessonProgramme.gradeOf(c.className)!,
  };
  if (grades.isEmpty) return const [3, 4, 5, 6];
  return grades.toList()..sort();
}

/// The first Saturday on or after today.
DateTime upcomingSaturday([DateTime? from]) =>
    AppDateUtils.nextSaturday(from);

/// Where the programme starts (the first session day of the Coptic year); the
/// lessons count weekly from it.
DateTime? firstSessionDay(SessionController session) {
  final year = session.currentYear;
  if (year == null) return null;
  return LessonProgramme.programmeStart(year.startDate, year.sessionWeekday);
}

/// "Gregorian date • the programme's month and week" for a lesson day.
String dateLine(DateTime date, DateTime firstDay, LessonProgramme programme) {
  final slot = programme.slotOn(date, firstDay);
  return slot == null
      ? AppDateUtils.formatDayDate(date)
      : '${AppDateUtils.formatDayDate(date)} • ${slot.label}';
}

/// The lesson(s) to prepare for one Saturday, one line per grade.
///
/// Loads the programme itself (it is small and kept for offline use).
class LessonOfDay extends StatefulWidget {
  const LessonOfDay({
    super.key,
    required this.date,
    this.title = AppStrings.lessonOfWeek,
    this.showExtras = true,
    this.reloadToken = 0,
    this.initiallyExpanded = true,
    this.openPrep = true,
  });

  final DateTime date;
  final String title;
  final bool showExtras;

  /// Whether the servant's own lesson opens its prep. Off on the prep page
  /// itself, where it would open the same page again.
  final bool openPrep;

  /// The admin home opens it closed, to keep the page short.
  final bool initiallyExpanded;

  /// Changes when the home reloads (pull-to-refresh, or data changed
  /// elsewhere); the card then fetches again, keeping what it shows meanwhile.
  final int reloadToken;

  @override
  State<LessonOfDay> createState() => _LessonOfDayState();
}

class _LessonOfDayState extends State<LessonOfDay> {
  late Future<LessonProgramme> _programme =
      const LessonRepository().programme();

  @override
  void didUpdateWidget(LessonOfDay old) {
    super.didUpdateWidget(old);
    if (old.reloadToken != widget.reloadToken) {
      _programme = const LessonRepository().programme();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final grades = gradesFor(session);
    final firstDay = firstSessionDay(session);
    return FutureBuilder<LessonProgramme>(
      future: _programme,
      builder: (context, snapshot) {
        final programme = snapshot.data;
        if (programme == null || programme.isEmpty || firstDay == null) {
          // Loading, no programme loaded yet, or offline without a copy.
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: SectionCard(
            title: widget.title,
            icon: Icons.menu_book_rounded,
            accent: AppColors.olive,
            collapsible: true,
            initiallyExpanded: widget.initiallyExpanded,
            child: LessonBlock(
              date: widget.date,
              firstDay: firstDay,
              grades: grades,
              programme: programme,
              showExtras: widget.showExtras,
              ownGrades: widget.openPrep ? ownGradesOf(session) : const {},
            ),
          ),
        );
      },
    );
  }
}

/// The date line plus each grade's lesson (and the shared pulpit and hymns).
class LessonBlock extends StatelessWidget {
  const LessonBlock({
    super.key,
    required this.date,
    required this.firstDay,
    required this.grades,
    required this.programme,
    this.showExtras = true,
    this.showDate = true,
    this.ownGrades = const {},
    this.compact = false,
  });

  /// A shorter lone-lesson card (the home).
  final bool compact;

  final DateTime date;
  final DateTime firstDay;
  final List<int> grades;
  final LessonProgramme programme;
  final bool showExtras;

  /// The date line on top; the programme page draws its own header.
  final bool showDate;

  /// The grades this person serves: their «صف» tag opens the lesson prep.
  final Set<int> ownGrades;

  VoidCallback? _prepTap(BuildContext context, int grade) =>
      ownGrades.contains(grade)
          ? () => openLessonPrepFor(context, grade: grade, date: date)
          : null;

  @override
  Widget build(BuildContext context) {
    final extras = programme.extrasOn(date, firstDay: firstDay);
    final lessons = {
      for (final g in grades)
        g: programme.lessonOn(date, g, firstDay: firstDay),
    };
    final hasAny = lessons.values.any((l) => l != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showDate) ...[
          Text(
            dateLine(date, firstDay, programme),
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
        ],
        if (!hasAny)
          switch (programme.breakInfoOn(date)) {
            final info? => BreakNotice(info),
            null => const Text(
                AppStrings.noLessonThisWeek,
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
          },
        if (lessons.values.where((l) => l != null).length == 1)
          for (final entry in lessons.entries.where((e) => e.value != null))
            LessonSingle(
              grade: entry.key,
              lesson: entry.value!,
              onTap: _prepTap(context, entry.key),
              compact: compact,
            )
        else
        for (final entry in lessons.entries.where((e) => e.value != null))
          LessonRow(
            grade: entry.key,
            lesson: entry.value!,
            last: entry.key ==
                lessons.entries.where((e) => e.value != null).last.key,
            onTap: _prepTap(context, entry.key),
          ),
        if (showExtras && extras?.pulpit != null)
          InfoRow(
            label: AppStrings.pulpit,
            value: extras!.pulpit,
            icon: Icons.record_voice_over_outlined,
          ),
        if (showExtras && extras?.hymns != null)
          InfoRow(
            label: AppStrings.hymns,
            value: extras!.hymns,
            icon: Icons.music_note_outlined,
          ),
      ],
    );
  }
}

/// One grade's lesson in a list of several, as ONE compact line: the «صف 3»
/// tag, the title (it wraps to a second line only when it must), the page
/// (kept whole, never «ص / 94») and a small paperclip for the teaching aids.
class LessonRow extends StatelessWidget {
  const LessonRow({
    super.key,
    required this.grade,
    required this.lesson,
    required this.last,
    this.onTap,
  });

  final int grade;
  final Lesson lesson;
  final bool last;

  /// Set for the servant's own grade: the tag opens the lesson prep.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: 40),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(
                  color: AppColors.navy.withValues(alpha: 0.06),
                ),
              ),
      ),
      child: Row(
        children: [
          _GradeTag(
            label: AppStrings.gradeLabel(grade),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            radius: 7,
            fontSize: 11.5,
            tint: 0.14,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                lesson.title,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (lesson.page != null) ...[
            const SizedBox(width: 6),
            Text(
              '${AppStrings.page} ${lesson.page}',
              softWrap: false,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ],
          // What أمين الخدمة attached, and shared preps.
          Tooltip(
            message: AppStrings.materialsLink,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => showLessonMaterials(context, lesson: lesson),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: AppColors.skyTint,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.attach_file_rounded,
                        size: 14, color: AppColors.skyText),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return row;
    // The whole row (not only the small tag) opens the prep.
    return Semantics(
      button: true,
      label: AppStrings.submitLessonPrep,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: tap, child: row),
      ),
    );
  }
}

/// The «صف N» tag of a lesson. The row or card around it is what opens the
/// lesson prep, so the tag itself is only a label.
class _GradeTag extends StatelessWidget {
  const _GradeTag({
    required this.label,
    required this.padding,
    required this.radius,
    required this.fontSize,
    required this.tint,
  });

  final String label;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double fontSize;

  /// The opacity of the olive background.
  final double tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.olive.withValues(alpha: tint),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: AppColors.oliveText,
        ),
      ),
    );
  }
}

/// A lone lesson (a servant's own grade) with room to read: the «صف 3» tag
/// and its page on one line, the title in a larger size, and the teaching
/// aids as a labelled button (an unlabelled paperclip says nothing when it is
/// the only thing there).
class LessonSingle extends StatelessWidget {
  const LessonSingle({
    super.key,
    required this.grade,
    required this.lesson,
    this.onTap,
    this.compact = false,
  });

  final bool compact;
  final int grade;

  /// Set for the servant's own grade: the tag opens the lesson prep.
  final VoidCallback? onTap;
  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    final card = Container(
      width: double.infinity,
      padding: compact
          ? const EdgeInsets.fromLTRB(12, 8, 12, 8)
          : const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _GradeTag(
                label: AppStrings.gradeLabel(grade),
                    padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                radius: 8,
                fontSize: 12,
                tint: 0.18,
              ),
              if (tap != null) ...[
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    AppStrings.submitLessonPrep,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.oliveText,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_left_rounded,
                    size: 20, color: AppColors.oliveText),
              ],
            ],
          ),
          SizedBox(height: compact ? 4 : 8),
          // The title gets the full width; the page is a chip under it, not a
          // loose number at the far edge.
          Text(
            lesson.title,
            style: TextStyle(
              fontSize: compact ? 15.5 : 17,
              height: compact ? 1.35 : 1.45,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          SizedBox(height: compact ? 6 : 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (lesson.page != null)
                Container(
                  height: compact ? 30 : 44,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.menu_book_rounded,
                          size: compact ? 14 : 18, color: AppColors.navy),
                      const SizedBox(width: 6),
                      Text(
                        '${AppStrings.page} ${lesson.page}',
                        softWrap: false,
                        style: TextStyle(
                          fontSize: compact ? 12 : 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                    ],
                  ),
                ),
              Material(
                color: AppColors.skyTint,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => showLessonMaterials(context, lesson: lesson),
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: compact ? 30 : 44),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: compact ? 10 : 14),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.attach_file_rounded,
                              size: compact ? 14 : 18, color: AppColors.skyText),
                          SizedBox(width: 6),
                          Text(
                            AppStrings.materialsLink,
                            style: TextStyle(
                              fontSize: compact ? 11.5 : 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.skyText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    // The whole card (not only the small tag) opens the prep.
    final body = tap == null
        ? card
        : Semantics(
            button: true,
            label: AppStrings.submitLessonPrep,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: tap,
              child: card,
            ),
          );
    return Material(
      color: AppColors.olive.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
  }
}

/// A no-lesson Saturday: its reason large, then its kind and what happens to
/// the lesson. A day with no reason says the second line only.
class BreakNotice extends StatelessWidget {
  const BreakNotice(this.info, {super.key});

  final LessonBreak info;

  @override
  Widget build(BuildContext context) {
    final color = breakColor(info.kind);
    final why = info.why;
    final summary = AppStrings.breakSummary(
      info.kind.label,
      holiday: info.kind == LessonBreakKind.holiday,
      postponed: info.shift,
    );
    return Container(
      // The whole width of its card.
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(breakIcon(info), color: AppColors.readable(color)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (why != null)
                  Text(
                    why,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                Text(
                  summary,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    fontWeight:
                        why == null ? FontWeight.w800 : FontWeight.w600,
                    color: why == null ? null : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
