import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/date_picker.dart';
import '../../core/widgets/motion.dart';
import '../../data/services/file_service.dart';
import '../../state/session_controller.dart';
import 'certificate.dart';
import 'year_end_data.dart';

/// «قفل السنة», for أمين الخدمة: the wizard from a month before the year ends,
/// and the certificates of the years already closed at any time.
class YearEndScreen extends StatelessWidget {
  const YearEndScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const repository = YearEndRepository();
    final year = context.read<SessionController>().currentYear;
    final near = year != null && yearEndIsNear(year, DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.yearEndTitle)),
      body: SafeArea(
        child: near
            ? AsyncSection<YearEndData>(
                load: repository.load,
                enableRefresh: false,
                builder: (context, data, _) => YearEndWizard(
                  data: data,
                  close: repository.close,
                  onClosed: () async {
                    final session = context.read<SessionController>();
                    await session.refreshAll();
                    await session.refreshClasses();
                  },
                ),
              )
            : AsyncSection<List<(String, List<YearAward>)>>(
                load: repository.savedAwards,
                builder: (context, years, _) => ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      year == null
                          ? 'مفيش سنة حالية.'
                          : 'قفل السنة بيفتح قبل نهايتها بشهر. السنة الحالية '
                              'بتخلص ${AppDateUtils.formatDate(year.endDate)}.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    for (final (name, awards) in years) ...[
                      const SizedBox(height: 16),
                      SectionCard(
                        title: 'شهادات سنة $name',
                        child: FilledButton.icon(
                          onPressed: () =>
                              shareCertificates(context, name, awards),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: Text('حمّل PDF (${awards.length})'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

/// All of [awards] in one PDF, handed to the share sheet.
Future<void> shareCertificates(
    BuildContext context, String yearName, List<YearAward> awards) async {
  await Ui.runGuarded(context, () async {
    final bytes = await certificatesPdf(
        [for (final a in awards) a.certificate(yearName)]);
    await FileService.saveAndSharePdf(
      fileName:
          'شهادات ${yearName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')}.pdf',
      bytes: bytes,
    );
  });
}

const _noClass = '';

/// The seven steps. Nothing is saved until «اقفل السنة» on the last one.
class YearEndWizard extends StatefulWidget {
  const YearEndWizard({
    super.key,
    required this.data,
    required this.close,
    this.onClosed,
    this.today,
  });

  final YearEndData data;
  final Future<void> Function({
    required Map<String, dynamic> newYear,
    required Map<String, String?> servantMoves,
    required List<YearAward> awards,
  }) close;
  final Future<void> Function()? onClosed;

  /// Tests set the day; otherwise it is now.
  final DateTime? today;

  @override
  State<YearEndWizard> createState() => _YearEndWizardState();
}

class _YearEndWizardState extends State<YearEndWizard> {
  static const _steps = [
    (Icons.fact_check_rounded, 'مراجعة السنة', 'تنبيهات بس — تقدر تكمّل برضه.'),
    (Icons.emoji_events_rounded, 'أبطال السنة', 'اختار مين ياخد شهادة.'),
    (Icons.workspace_premium_rounded, 'الشهادات', 'شكلها كده في الطباعة.'),
    (Icons.event_rounded, 'السنة الجديدة', 'راجع الاسم والتواريخ.'),
    (Icons.trending_up_rounded, 'ترقية الفصول', 'معاينة — لسه مفيش حاجة اتغيّرت.'),
    (Icons.groups_rounded, 'الخدام', 'بيطلعوا مع فصلهم، غيّر اللي محتاج بس.'),
    (Icons.flag_rounded, 'تأكيد', 'آخر نظرة قبل قفل السنة.'),
  ];

  int _step = 0;
  late final Set<String> _chosen = {for (final a in _data.awards) a.key};

  /// servantId -> class name ('' = none), only for those changed by hand.
  final Map<String, String> _moves = {};

  late final _name = TextEditingController(text: _nextName(_data.year.name));
  late final _points = [
    for (final p in [
      _data.year.pointsSundaySchool,
      _data.year.pointsVespers,
      _data.year.pointsMass,
      _data.year.pointsConfession,
    ])
      TextEditingController(text: '$p'),
  ];
  late DateTime _start = _aYearLater(_data.year.startDate);
  late DateTime _end = _aYearLater(_data.year.endDate);
  Future<Uint8List>? _preview;
  bool _closed = false;

  YearEndData get _data => widget.data;

  List<YearAward> get _awards =>
      [for (final a in _data.awards) if (_chosen.contains(a.key)) a];

  static DateTime _aYearLater(DateTime d) =>
      DateTime(d.year + 1, d.month, d.day);

  /// «2026 / 2027» -> «2027 / 2028»; empty when the name holds no year.
  static String _nextName(String name) {
    final years = RegExp(r'\d{4}');
    return years.hasMatch(name)
        ? name.replaceAllMapped(years, (m) => '${int.parse(m[0]!) + 1}')
        : '';
  }

  @override
  void dispose() {
    _name.dispose();
    for (final c in _points) {
      c.dispose();
    }
    super.dispose();
  }

  /// What stops leaving the new-year step, if anything.
  String? get _yearProblem {
    if (_name.text.trim().isEmpty) return AppStrings.yearNameRequired;
    if (_name.text.trim() == _data.year.name) return 'اسم السنة متكرر';
    if (!_end.isAfter(_start)) return AppStrings.endBeforeStart;
    if (_points.any((c) => (int.tryParse(c.text.trim()) ?? 0) <= 0)) {
      return 'النقط لازم تكون أكبر من صفر';
    }
    return null;
  }

  void _next() {
    if (_step == 3 && _yearProblem != null) {
      Ui.info(context, _yearProblem!);
      return;
    }
    setState(() {
      _step++;
      if (_step == 2) _preview = null;
    });
  }

  Future<void> _close() async {
    final confirmed = await Ui.confirm(
      context,
      title: AppStrings.yearEndTitle,
      message: 'هتتقفل سنة ${_data.year.name} وتبدأ ${_name.text.trim()}. '
          'مفيش رجوع بعدها.',
      confirmLabel: 'اقفل السنة',
      destructive: true,
    );
    if (!confirmed || !mounted || !Ui.requireOnline(context)) return;
    final ok = await Ui.runGuarded(context, () async {
      await widget.close(
        newYear: {
          'name': _name.text.trim(),
          'startDate': AppDateUtils.toIsoDate(_start),
          'endDate': AppDateUtils.toIsoDate(_end),
          'pointsSundaySchool': int.parse(_points[0].text.trim()),
          'pointsVespers': int.parse(_points[1].text.trim()),
          'pointsMass': int.parse(_points[2].text.trim()),
          'pointsConfession': int.parse(_points[3].text.trim()),
        },
        servantMoves: {
          for (final m in _moves.entries)
            m.key: m.value == _noClass ? null : m.value,
        },
        awards: _awards,
      );
    });
    if (!ok || !mounted) return;
    setState(() => _closed = true);
    await widget.onClosed?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 32),
          if (!reduceMotion(context))
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: const Icon(Icons.celebration_rounded,
                  size: 72, color: AppColors.gold),
            ),
          const EmptyState(
            icon: Icons.check_circle_outline,
            title: 'السنة اتقفلت',
            body: 'الشهادات محفوظة، وتقدر تحمّلها من هنا في أي وقت.',
          ),
          if (_awards.isNotEmpty)
            FilledButton.icon(
              onPressed: () =>
                  shareCertificates(context, _data.year.name, _awards),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text('حمّل PDF (${_awards.length})'),
            ),
        ],
      );
    }
    final last = _step == _steps.length - 1;
    final ended = yearHasEnded(_data.year, widget.today ?? DateTime.now());
    return Column(
      children: [
        _header(context),
        Expanded(
          child: AnimatedSwitcher(
            duration: reduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 280),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                        begin: const Offset(-0.08, 0), end: Offset.zero)
                    .animate(animation),
                child: child,
              ),
            ),
            // Only the new step stays: two lists at once would overlap.
            layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
            child: ListView(
              key: ValueKey(_step),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: staggerAll(switch (_step) {
                0 => _check(),
                1 => _champions(),
                2 => _certificates(),
                3 => _newYear(),
                4 => _promotion(),
                5 => _servants(),
                _ => _summary(),
              }),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (last && !ended)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'الزرار يشتغل من '
                    '${AppDateUtils.formatDayDate(closableFrom(_data.year))}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
              Row(
                children: [
                  if (_step > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _step--),
                        child: const Text('رجوع'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 2,
                    child: last
                        ? FilledButton(
                            key: const Key('closeYear'),
                            style: FilledButton.styleFrom(
                                backgroundColor: AppColors.maroon),
                            onPressed: ended ? _close : null,
                            child: const Text('اقفل السنة'),
                          )
                        : FilledButton(
                            onPressed: _next,
                            child: const Text('كمّل'),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The step's picture, name and one line about it, over a row of dots.
  Widget _header(BuildContext context) {
    final (icon, title, hint) = _steps[_step];
    final quick =
        reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 300);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _steps.length; i++)
                AnimatedContainer(
                  duration: quick,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _step ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i <= _step ? AppColors.gold : AppColors.navyTint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TweenAnimationBuilder<double>(
            key: ValueKey(_step),
            tween: Tween(begin: 0.6, end: 1),
            duration: quick,
            curve: Curves.easeOutBack,
            builder: (_, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: CircleAvatar(
              radius: 28,
              backgroundColor: AppColors.goldTint,
              child: Icon(icon, size: 30, color: AppColors.maroon),
            ),
          ),
          const SizedBox(height: 8),
          Text(title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(
            '$hint  (${_step + 1} من ${_steps.length})',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  /// A soft card with an icon bubble.
  Widget _line(IconData icon, String title,
          [String? subtitle, Color color = AppColors.navy]) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(icon, color: color),
          ),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
        ),
      );

  List<Widget> _check() {
    Widget item(int count, String text, String done, [String? detail]) =>
        _line(
          count == 0 ? Icons.check_rounded : Icons.priority_high_rounded,
          count == 0 ? done : '$count $text',
          count == 0 ? null : detail,
          count == 0 ? AppColors.success : AppColors.warning,
        );
    return [
      item(_data.untaken, 'سبت الغياب ما اتسجلش فيه (لكل فصل)',
          'الغياب متسجل كله'),
      item(_data.missingInfo, 'مخدوم بياناته ناقصة', 'البيانات كاملة'),
      item(_data.pendingPreps, 'تحضير مستني مراجعة', 'التحضيرات متراجعة'),
      item(
        _data.classesWithoutServants.length,
        'فصل من غير خدام',
        'كل الفصول ليها خدام',
        _data.classesWithoutServants.join('، '),
      ),
    ];
  }

  List<Widget> _champions() {
    final today = widget.today ?? DateTime.now();
    if (_data.awards.isEmpty) {
      return [_line(Icons.info_outline, 'مفيش نقط متسجلة السنة دي')];
    }
    final byClass = <String, List<YearAward>>{};
    for (final a in _data.awards) {
      byClass.putIfAbsent(a.className, () => []).add(a);
    }
    return [
      if (!yearHasEnded(_data.year, today))
        const Text('القايمة لحد النهارده، ولسه ممكن تتغيّر.',
            style: TextStyle(color: AppColors.muted)),
      for (final (i, entry) in byClass.entries.indexed)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            initiallyExpanded: i == 0,
            maintainState: false,
            shape: const Border(),
            title: Text(entry.key,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(
              '${entry.value.where((a) => _chosen.contains(a.key)).length}'
              ' من ${entry.value.length} شهادة',
            ),
            children: [
              for (final a in entry.value)
                CheckboxListTile(
                  dense: true,
                  value: _chosen.contains(a.key),
                  title: Text(a.childName),
                  subtitle: Text('${a.title} • ${a.points} نقطة'),
                  onChanged: (on) => setState(() =>
                      on! ? _chosen.add(a.key) : _chosen.remove(a.key)),
                ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _certificates() {
    final awards = _awards;
    if (awards.isEmpty) {
      return [_line(Icons.info_outline, 'ما اخترتش حد ياخد شهادة')];
    }
    return [
      FutureBuilder<Uint8List>(
        future: _preview ??= _png(awards.first.certificate(_data.year.name)),
        builder: (context, snapshot) => AspectRatio(
          aspectRatio: certificateSize.aspectRatio,
          child: snapshot.hasData
              ? Image.memory(snapshot.data!)
              : const Center(child: CircularProgressIndicator()),
        ),
      ),
      const SizedBox(height: 8),
      Text('١ من ${awards.length} • PDF واحد للطباعة A4',
          textAlign: TextAlign.center),
      OutlinedButton.icon(
        onPressed: () => shareCertificates(context, _data.year.name, awards),
        icon: const Icon(Icons.picture_as_pdf_outlined),
        label: const Text('حمّل PDF'),
      ),
    ];
  }

  static Future<Uint8List> _png(Certificate certificate) async {
    final image = await drawCertificate(certificate);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  List<Widget> _newYear() {
    Widget date(String label, DateTime value, ValueChanged<DateTime> set) =>
        Card(
          child: ListTile(
            title: Text(label),
            subtitle: Text(AppDateUtils.formatDayDate(value)),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: () async {
              final picked = await pickDate(
                context: context,
                initialDate: value,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (picked != null && mounted) setState(() => set(picked));
            },
          ),
        );
    final labels = [
      AppStrings.sundaySchool,
      AppStrings.vespers,
      AppStrings.mass,
      AppStrings.confession,
    ];
    return [
      TextField(
        controller: _name,
        decoration: const InputDecoration(labelText: AppStrings.yearName),
      ),
      const SizedBox(height: 8),
      date(AppStrings.startDate, _start, (d) => _start = d),
      date(AppStrings.endDate, _end, (d) => _end = d),
      for (var i = 0; i < labels.length; i++) ...[
        const SizedBox(height: 8),
        TextField(
          controller: _points[i],
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
              labelText: labels[i], suffixText: AppStrings.points),
        ),
      ],
    ];
  }

  List<Widget> _promotion() => [
        for (final a in _data.plan.archived)
          _line(Icons.archive_outlined, '${a.from} ← أرشيف',
              '«${a.from} ${_data.year.name}» مع ${a.children} مخدوم'),
        for (final m in _data.plan.moves)
          _line(Icons.upgrade, '${m.from} ← ${m.to}',
              '${m.children} مخدوم، مع خدامه'),
        for (final c in _data.plan.created)
          _line(Icons.add_circle_outline, '$c جديد', 'فاضي'),
      ];

  List<Widget> _servants() => [
        for (final s in _data.servants)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _moves[s.id] ??
                  (_data.classNames.contains(s.className)
                      ? s.className!
                      : _noClass),
              decoration: InputDecoration(labelText: s.name),
              items: [
                const DropdownMenuItem(
                    value: _noClass, child: Text('من غير فصل')),
                for (final c in _data.classNames)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (value) => setState(() {
                if (value == (s.className ?? _noClass)) {
                  _moves.remove(s.id);
                } else {
                  _moves[s.id] = value!;
                }
              }),
            ),
          ),
      ];

  List<Widget> _summary() => [
        _line(Icons.workspace_premium_outlined,
            '${_awards.length} شهادة هتتحفظ'),
        _line(
          Icons.date_range,
          'سنة ${_name.text.trim()}',
          'من ${AppDateUtils.formatDate(_start)} '
              'لـ ${AppDateUtils.formatDate(_end)}',
        ),
        _line(
          Icons.upgrade,
          '${_data.plan.moves.length} فصول تترقّى، '
              '${_data.plan.archived.length} للأرشيف، '
              '${_data.plan.created.length} جداد',
        ),
        _line(Icons.swap_horiz, '${_moves.length} خدام يتنقلوا'),
        const Text('بعد كده النقط والسلاسل تبدأ من صفر في السنة الجديدة.',
            style: TextStyle(color: AppColors.muted)),
      ];
}
