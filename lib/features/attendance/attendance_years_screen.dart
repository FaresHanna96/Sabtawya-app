import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/attendance.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../state/session_controller.dart';
import '../../core/widgets/date_picker.dart';
import '../year_end/year_end_screen.dart';

/// Admin-only management of attendance years.
///
/// A year owns the scoring configuration and the Saturday calendar, so adding
/// next year is all it takes to carry the system forward: sessions are
/// generated from its start and end dates for every active class.
class AttendanceYearsScreen extends StatefulWidget {
  const AttendanceYearsScreen({super.key});

  @override
  State<AttendanceYearsScreen> createState() => _AttendanceYearsScreenState();
}

class _AttendanceYearsScreenState extends State<AttendanceYearsScreen> {
  static const _repository = AttendanceRepository();

  final _sectionKey = GlobalKey<AsyncSectionState<List<AttendanceYear>>>();

  Future<void> _reload() async {
    await _sectionKey.currentState?.reload();
    if (mounted) await context.read<SessionController>().refreshAll();
  }

  Future<void> _addOrEdit([AttendanceYear? existing]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _YearFormScreen(existing: existing),
      ),
    );
    if (saved == true) await _reload();
  }

  /// The wizard may have closed the year, so the list is read again.
  Future<void> _yearEnd() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const YearEndScreen()),
    );
    if (mounted) await _reload();
  }

  Future<void> _setCurrent(AttendanceYear year) async {
    final confirmed = await Ui.confirm(
      context,
      title: AppStrings.setAsCurrent,
      message: year.name,
    );
    if (!confirmed || !mounted) return;

    final ok = await Ui.runGuarded(
      context,
      () => _repository.setCurrentYear(year.id),
      successMessage: AppStrings.saved,
    );
    if (ok) await _reload();
  }

  Future<void> _generate(AttendanceYear year) async {
    var created = 0;
    final ok = await Ui.runGuarded(
      context,
      () async {
        created = await _repository.generateSessions(yearId: year.id);
      },
    );
    if (!ok || !mounted) return;

    Ui.success(context, '${AppStrings.sessionsGenerated}: $created');
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.attendanceYears)),
      body: SafeArea(
        child: AsyncSection<List<AttendanceYear>>(
          key: _sectionKey,
          load: _repository.years,
          builder: (context, years, reload) {
            if (years.isEmpty) {
              return ListView(
                children: [
                  const SizedBox(height: 40),
                  EmptyState(
                    icon: Icons.calendar_month_outlined,
                    title: AppStrings.noData,
                    action: FilledButton.icon(
                      onPressed: _addOrEdit,
                      icon: const Icon(Icons.add),
                      label: const Text(AppStrings.addAttendanceYear),
                    ),
                  ),
                ],
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: years.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) =>
                  staggered(index, Builder(builder: (context) {
                final year = years[index];
                return _YearCard(
                  year: year,
                  onEdit: () => _addOrEdit(year),
                  onGenerate: () => _generate(year),
                  onSetCurrent: () => _setCurrent(year),
                  onYearEnd: _yearEnd,
                );
              })),
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addOrEdit,
        icon: const Icon(Icons.add),
        label: const Text(AppStrings.addAttendanceYear),
      ),
    );
  }
}

/// One year at a glance: its dates, how far it has gone and its points. The
/// rarer actions sit in the ⋮ menu.
class _YearCard extends StatelessWidget {
  const _YearCard({
    required this.year,
    required this.onEdit,
    required this.onGenerate,
    required this.onSetCurrent,
    required this.onYearEnd,
  });

  final AttendanceYear year;
  final VoidCallback onEdit;
  final VoidCallback onGenerate;
  final VoidCallback onSetCurrent;
  final VoidCallback onYearEnd;

  @override
  Widget build(BuildContext context) {
    final total = year.endDate.difference(year.startDate).inDays;
    final gone = DateTime.now().difference(year.startDate).inDays;
    final progress = total <= 0 ? 0.0 : (gone / total).clamp(0.0, 1.0);
    final points = [
      (Icons.menu_book_rounded, AppStrings.sundaySchool, year.pointsSundaySchool),
      (Icons.nights_stay_rounded, AppStrings.vespers, year.pointsVespers),
      (Icons.church_rounded, AppStrings.mass, year.pointsMass),
      (Icons.favorite_rounded, AppStrings.confession, year.pointsConfession),
    ];
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(year.name,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(
                      '${AppDateUtils.formatDate(year.startDate)} – '
                      '${AppDateUtils.formatDate(year.endDate)}',
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              if (year.isCurrent)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.oliveTint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    AppStrings.currentYear,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.oliveText,
                    ),
                  ),
                ),
              PopupMenuButton<VoidCallback>(
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: onEdit, child: const Text(AppStrings.edit)),
                  PopupMenuItem(
                      value: onGenerate,
                      child: const Text(AppStrings.generateSessions)),
                ],
              ),
            ],
          ),
          if (year.isCurrent) ...[
            const SizedBox(height: 12),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  color: AppColors.olive,
                  backgroundColor: AppColors.oliveTint,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (icon, label, value) in points)
                Expanded(
                  child: Tooltip(
                    message: label,
                    child: Column(
                      children: [
                        Icon(icon, size: 20, color: AppColors.goldText),
                        Text('$value',
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                          label.replaceFirst('حضور ', ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (year.isCurrent)
            Bounce(
              child: FilledButton.tonalIcon(
                onPressed: onYearEnd,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.goldTint,
                  foregroundColor: AppColors.maroon,
                ),
                icon: const Icon(Icons.workspace_premium_rounded),
                label: const Text(AppStrings.yearEndTitle),
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: onSetCurrent,
              icon: const Icon(Icons.check, size: 16),
              label: const Text(AppStrings.setAsCurrent),
            ),
        ],
      ),
    );
  }
}

class _YearFormScreen extends StatefulWidget {
  const _YearFormScreen({this.existing});

  final AttendanceYear? existing;

  @override
  State<_YearFormScreen> createState() => _YearFormScreenState();
}

class _YearFormScreenState extends State<_YearFormScreen> {
  static const _repository = AttendanceRepository();

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _sundaySchool;
  late final TextEditingController _vespers;
  late final TextEditingController _mass;
  late final TextEditingController _confession;

  late DateTime _start;
  late DateTime _end;
  bool _makeCurrent = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final now = DateTime.now();

    _name = TextEditingController(text: existing?.name ?? '');
    _sundaySchool =
        TextEditingController(text: '${existing?.pointsSundaySchool ?? 5}');
    _vespers = TextEditingController(text: '${existing?.pointsVespers ?? 5}');
    _mass = TextEditingController(text: '${existing?.pointsMass ?? 5}');
    _confession =
        TextEditingController(text: '${existing?.pointsConfession ?? 5}');
    _start = existing?.startDate ?? DateTime(now.year, 10, 1);
    _end = existing?.endDate ?? DateTime(now.year + 1, 9, 30);
  }

  @override
  void dispose() {
    _name.dispose();
    _sundaySchool.dispose();
    _vespers.dispose();
    _mass.dispose();
    _confession.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _start : _end;
    final picked = await pickDate(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _start = picked;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_end.isAfter(_start)) {
      Ui.info(context, AppStrings.endBeforeStart);
      return;
    }

    final points = (
      sundaySchool: int.tryParse(_sundaySchool.text.trim()) ?? 5,
      vespers: int.tryParse(_vespers.text.trim()) ?? 5,
      mass: int.tryParse(_mass.text.trim()) ?? 5,
      confession: int.tryParse(_confession.text.trim()) ?? 5,
    );
    final existing = widget.existing;

    final ok = await Ui.runGuarded(
      context,
      () async {
        if (existing == null) {
          await _repository.createYear(
            name: _name.text,
            startDate: _start,
            endDate: _end,
            pointsSundaySchool: points.sundaySchool,
            pointsVespers: points.vespers,
            pointsMass: points.mass,
            pointsConfession: points.confession,
            makeCurrent: _makeCurrent,
          );
        } else {
          await _repository.updateYear(
            yearId: existing.id,
            name: _name.text,
            startDate: _start,
            endDate: _end,
            pointsSundaySchool: points.sundaySchool,
            pointsVespers: points.vespers,
            pointsMass: points.mass,
            pointsConfession: points.confession,
          );
        }
      },
      successMessage: AppStrings.saved,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing
              ? AppStrings.editAttendanceYear
              : AppStrings.addAttendanceYear,
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionCard(
                child: Column(
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: AppStrings.yearName,
                        prefixIcon: Icon(Icons.calendar_month_outlined),
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                              ? AppStrings.yearNameRequired
                              : null,
                    ),
                    const SizedBox(height: 14),
                    _dateField(
                      label: AppStrings.startDate,
                      value: _start,
                      onTap: () => _pickDate(isStart: true),
                    ),
                    const SizedBox(height: 14),
                    _dateField(
                      label: AppStrings.endDate,
                      value: _end,
                      onTap: () => _pickDate(isStart: false),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: AppStrings.pointsPerActivity,
                icon: Icons.star_rounded,
                accent: AppColors.gold,
                child: Column(
                  children: [
                    _pointsField(AppStrings.sundaySchool, _sundaySchool),
                    const SizedBox(height: 12),
                    _pointsField(AppStrings.vespers, _vespers),
                    const SizedBox(height: 12),
                    _pointsField(AppStrings.mass, _mass),
                    const SizedBox(height: 12),
                    _pointsField(AppStrings.confession, _confession),
                  ],
                ),
              ),
              if (!isEditing) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _makeCurrent,
                  title: const Text(AppStrings.setAsCurrent),
                  onChanged: (value) => setState(() => _makeCurrent = value),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check),
                label: const Text(AppStrings.save),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateField({
    required String label,
    required DateTime value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.event_outlined),
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20),
        ),
        child: Text(
          AppDateUtils.formatDayDate(value),
          style: const TextStyle(fontSize: 15),
        ),
      ),
    );
  }

  Widget _pointsField(String label, TextEditingController controller) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
      ],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.star_outline),
        suffixText: AppStrings.points,
      ),
      validator: (value) {
        final points = int.tryParse(value?.trim() ?? '');
        return (points == null || points <= 0) ? AppStrings.noData : null;
      },
    );
  }
}
