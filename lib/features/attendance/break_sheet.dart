import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/coptic_feasts.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/haptics.dart';
import '../../data/repositories/lesson_repository.dart';
import '../lessons/break_style.dart';

/// What the admin chose for a Saturday: [kind] null is a normal lesson day.
class BreakChoice {
  const BreakChoice({
    required this.kind,
    required this.shift,
    this.attendanceTaken = false,
    this.reason,
    this.reasonDetail,
  });

  final LessonBreakKind? kind;

  /// Always given with a [kind].
  final LessonBreakReason? reason;

  /// The feast or the typed words; null for a reason that says it all.
  final String? reasonDetail;
  final bool shift;

  /// A نشاط ترفيهي whose children's attendance is taken and counted.
  final bool attendanceTaken;
}

/// "فيه درس السبت ده؟": a normal day, إجازة or نشاط ترفيهي with the reason for
/// it, and what happens to the lesson (postponed a week, or cancelled). The one place both the
/// attendance screen and the lessons tab use. Null when closed without saving.
Future<BreakChoice?> showBreakSheet(
  BuildContext context, {
  required DateTime date,
  LessonBreak? current,
  bool hasRecords = false,
}) =>
    showModalBottomSheet<BreakChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => BreakSheet(
        date: date,
        current: current,
        hasRecords: hasRecords,
      ),
    );

@visibleForTesting
class BreakSheet extends StatefulWidget {
  const BreakSheet({
    super.key,
    required this.date,
    this.current,
    this.hasRecords = false,
  });

  final DateTime date;
  final LessonBreak? current;

  /// Attendance was already taken that day (it will stop counting).
  final bool hasRecords;

  @override
  State<BreakSheet> createState() => _BreakSheetState();
}

class _BreakSheetState extends State<BreakSheet> {
  late LessonBreakKind? _kind =
      widget.current?.kind ?? LessonBreakKind.activity;

  /// An activity has no answer until the admin gives one: a saved activity
  /// keeps its answers, a new one starts with none (null).
  bool get _savedActivity => widget.current?.kind == LessonBreakKind.activity;
  late bool? _shift = _savedActivity ? widget.current!.shift : null;
  late bool? _taken = _savedActivity ? widget.current!.attendanceTaken : null;
  late LessonBreakReason? _picked = widget.current?.reason;
  late String? _feast = _savedFeast();
  late final _text = TextEditingController(
    text: widget.current?.reason == LessonBreakReason.other
        ? widget.current?.reasonDetail
        : null,
  );

  /// The saved feast, unless it has since left the list.
  String? _savedFeast() {
    final saved = widget.current?.reasonDetail;
    return kCopticFeasts.contains(saved) ? saved : null;
  }

  final _scroll = ScrollController();

  /// Content is cut off below the visible part: a fade and a chevron say so.
  bool _moreBelow = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _setMoreBelow(_scroll.position);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _text.dispose();
    super.dispose();
  }

  void _setMoreBelow(ScrollMetrics m) {
    final more = m.pixels < m.maxScrollExtent - 4;
    if (more != _moreBelow) setState(() => _moreBelow = more);
  }

  bool _onScroll(Notification n) {
    // Depth 0 is the sheet itself; the reason's text box scrolls too.
    if (n is ScrollMetricsNotification && n.depth == 0) {
      _setMoreBelow(n.metrics);
    }
    if (n is ScrollNotification && n.depth == 0) _setMoreBelow(n.metrics);
    return false;
  }

  /// The picked reason, while the kind of day offers it.
  LessonBreakReason? get _reason =>
      (_kind?.reasons.contains(_picked) ?? false) ? _picked : null;

  String? get _detail => switch (_reason) {
        LessonBreakReason.feast => _feast,
        LessonBreakReason.other =>
          _text.text.trim().isEmpty ? null : _text.text.trim(),
        _ => null,
      };

  /// A kind that needs a reason and does not have its reason yet.
  bool get _needsReason {
    if (_kind == null) return false;
    final reason = _reason;
    return reason == null || (reason.needsDetail && _detail == null);
  }

  /// An activity that has not said what happens to the lesson and attendance.
  bool get _needsAnswers =>
      _kind == LessonBreakKind.activity && (_shift == null || _taken == null);

  /// A normal day, or a kind with its whole reason and answers.
  bool get _complete => !_needsReason && !_needsAnswers;

  /// Typing stops at the limit; a longer paste into a shorter text is cut.
  static TextEditingValue _withinLimit(
    TextEditingValue old,
    TextEditingValue next,
  ) {
    if (next.text.runes.length <= kBreakReasonMaxLength) return next;
    if (old.text.runes.length >= kBreakReasonMaxLength) return old;
    final cut =
        String.fromCharCodes(next.text.runes.take(kBreakReasonMaxLength));
    return TextEditingValue(
      text: cut,
      selection: TextSelection.collapsed(offset: cut.length),
    );
  }

  /// A compact choice card, two to a row: the reasons and the feasts.
  Widget _tile({
    required Key key,
    required IconData icon,
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      Semantics(
        key: key,
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: color.withValues(alpha: selected ? 0.14 : 0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : AppColors.muted.withValues(alpha: 0.2),
              width: 1.4,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Haptics.select();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: selected ? 0.9 : 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        selected ? Icons.check_rounded : icon,
                        size: 15,
                        color:
                            selected ? Colors.white : AppColors.readable(color),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.25,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  /// [tiles] two to a row, each pair the same height.
  Widget _grid(List<Widget> tiles) => Column(
        children: [
          for (var i = 0; i < tiles.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: tiles[i]),
                    const SizedBox(width: 8),
                    Expanded(
                      child: i + 1 < tiles.length
                          ? tiles[i + 1]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );

  static Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      );

  /// «السبب إيه؟», then what the chosen reason still needs.
  Widget _reasonFields() {
    final color = breakColor(_kind!);
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(AppStrings.breakReasonTitle),
          _grid([
            for (final reason in _kind!.reasons)
              _tile(
                key: ValueKey('breakReason_${reason.wire}'),
                icon: breakReasonIcon(reason),
                label: reason.label,
                color: color,
                selected: _reason == reason,
                onTap: () => setState(() => _picked = reason),
              ),
          ]),
          if (_reason == LessonBreakReason.feast) ...[
            _heading(AppStrings.breakFeastHint),
            _grid([
              for (final feast in kCopticFeasts)
                _tile(
                  key: ValueKey('breakFeast_$feast'),
                  icon: feastIcon(feast),
                  label: feast,
                  color: color,
                  selected: _feast == feast,
                  onTap: () => setState(() => _feast = feast),
                ),
            ]),
          ],
          if (_reason == LessonBreakReason.other)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                key: const ValueKey('breakReasonText'),
                controller: _text,
                // Ready to type, unless the words are already there.
                autofocus: _text.text.isEmpty,
                // Counted in code points, as the database counts them.
                inputFormatters: [
                  TextInputFormatter.withFunction(_withinLimit),
                ],
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: AppStrings.breakReasonTextHint,
                  prefixIcon: const Icon(Icons.edit_rounded),
                  counterText:
                      '${_text.text.runes.length}/$kBreakReasonMaxLength',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
        ],
      ),
    );
  }

  /// A tinted, rounded choice: [selected] shows the check and the border.
  Widget _choice({
    required IconData icon,
    required Color color,
    required String title,
    required String hint,
    required bool selected,
    required VoidCallback onTap,
    Key? key,
  }) =>
      Padding(
        key: key,
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: selected ? color.withValues(alpha: 0.10) : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected
                  ? color.withValues(alpha: 0.7)
                  : AppColors.muted.withValues(alpha: 0.25),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child:
                        Icon(icon, size: 16, color: AppColors.readable(color)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          hint,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    const Icon(Icons.check_circle, color: AppColors.success),
                ],
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return SafeArea(
      child: Padding(
        // Above the keyboard, for the typed reason.
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: Stack(
                children: [
                  NotificationListener<Notification>(
                    onNotification: _onScroll,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            AppStrings.breakSheetTitle,
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppDateUtils.formatDayDate(widget.date),
                            style: const TextStyle(
                                fontSize: 13, color: AppColors.muted),
                          ),
                          const SizedBox(height: 12),
                          if (widget.current != null)
                            _choice(
                              icon: Icons.menu_book_rounded,
                              color: AppColors.olive,
                              title: AppStrings.breakNone,
                              hint: AppStrings.breakNoneHint,
                              selected: _kind == null,
                              onTap: () => setState(() => _kind = null),
                            ),
                          _choice(
                            icon: Icons.celebration_rounded,
                            color: AppColors.gold,
                            title: AppStrings.breakActivity,
                            hint: AppStrings.breakActivityHint,
                            selected: _kind == LessonBreakKind.activity,
                            onTap: () => setState(
                                () => _kind = LessonBreakKind.activity),
                          ),
                          _choice(
                            icon: Icons.beach_access_rounded,
                            color: AppColors.sky,
                            title: AppStrings.breakHoliday,
                            hint: AppStrings.breakHolidayHint,
                            selected: _kind == LessonBreakKind.holiday,
                            onTap: () =>
                                setState(() => _kind = LessonBreakKind.holiday),
                          ),
                          if (_kind != null) _reasonFields(),
                          // A holiday is simply no lesson that day: only an activity also asks
                          // what becomes of the lesson (and about attendance).
                          if (_kind == LessonBreakKind.activity) ...[
                            const SizedBox(height: 6),
                            const Text(
                              AppStrings.breakWhatNext,
                              style: TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 8),
                            _choice(
                              key: const ValueKey('breakPostpone'),
                              icon: Icons.east_rounded,
                              color: AppColors.navy,
                              title: AppStrings.breakPostponeTitle,
                              hint: AppStrings.breakPostponeHint,
                              selected: _shift == true,
                              onTap: () => setState(() => _shift = true),
                            ),
                            _choice(
                              key: const ValueKey('breakCancel'),
                              icon: Icons.block_rounded,
                              color: AppColors.coral,
                              title: AppStrings.breakCancelTitle,
                              hint: AppStrings.breakCancelHint,
                              selected: _shift == false,
                              onTap: () => setState(() => _shift = false),
                            ),
                            if (_kind == LessonBreakKind.activity) ...[
                              const SizedBox(height: 6),
                              const Text(
                                AppStrings.breakAttendanceQuestion,
                                style: TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              _choice(
                                key: const ValueKey('breakAttendanceTaken'),
                                icon: Icons.how_to_reg_rounded,
                                color: AppColors.success,
                                title: AppStrings.breakAttendanceTakenTitle,
                                hint: AppStrings.breakAttendanceTakenHint,
                                selected: _taken == true,
                                onTap: () => setState(() => _taken = true),
                              ),
                              _choice(
                                key: const ValueKey('breakAttendanceNotTaken'),
                                icon: Icons.person_off_rounded,
                                color: AppColors.muted,
                                title: AppStrings.breakAttendanceNotTakenTitle,
                                hint: AppStrings.breakAttendanceNotTakenHint,
                                selected: _taken == false,
                                onTap: () => setState(() => _taken = false),
                              ),
                            ],
                          ],
                          if (_kind != null &&
                              widget.hasRecords &&
                              !(_kind == LessonBreakKind.activity &&
                                  _taken == true))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                AppStrings.breakHasRecords,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.warningText,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_moreBelow)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: Container(
                          height: 48,
                          alignment: Alignment.bottomCenter,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                surface.withValues(alpha: 0),
                                surface,
                              ],
                            ),
                          ),
                          child: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_complete)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        _needsReason
                            ? AppStrings.breakNeedReason
                            : AppStrings.breakNeedAnswers,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                  FilledButton(
                    onPressed: !_complete
                        ? null
                        : () => Navigator.of(context).pop(BreakChoice(
                              kind: _kind,
                              // A holiday's lesson is just not given.
                              shift: _kind == LessonBreakKind.holiday
                                  ? false
                                  : (_shift ?? true),
                              attendanceTaken:
                                  _kind == LessonBreakKind.activity &&
                                      (_taken ?? false),
                              // Both null on a normal day.
                              reason: _reason,
                              reasonDetail: _detail,
                            )),
                    child: const Text(AppStrings.save),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
