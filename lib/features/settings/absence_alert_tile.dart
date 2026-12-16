import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/ui.dart';
import '../../data/supabase/db.dart';
import 'settings_row.dart';

Future<String?> _readLevels() async {
  try {
    final v = await Db.client
        .rpc('get_app_setting', params: {'p_key': 'absence_alert_levels'});
    return v?.toString();
  } catch (e) {
    throw AppFailure.from(e);
  }
}

/// The stored levels, or the default when there are none.
List<int> _levelsOf(String? stored) =>
    AbsenceAlertTile.parseLevels(stored ?? '2,3') ?? const [2, 3];

/// «تنبيهات الغياب» in الإعدادات: says the current choice; a tap opens
/// [AbsenceAlertTile] in a sheet to change it.
class AbsenceAlertRow extends StatefulWidget {
  const AbsenceAlertRow({super.key, this.load, this.save});

  /// Replaceable in tests.
  final Future<String?> Function()? load;
  final Future<void> Function(String levels)? save;

  @override
  State<AbsenceAlertRow> createState() => _AbsenceAlertRowState();
}

class _AbsenceAlertRowState extends State<AbsenceAlertRow> {
  List<int>? _levels;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    List<int>? levels;
    try {
      levels = _levelsOf(await (widget.load ?? _readLevels)());
    } catch (_) {
      // The row says so; the sheet offers to try again.
    }
    if (!mounted) return;
    setState(() {
      _levels = levels;
      _failed = levels == null;
    });
  }

  Future<void> _open() async {
    await showSettingsSheet(
      context,
      title: AppStrings.absenceAlertSettings,
      builder: (sheet) => AbsenceAlertTile(
        load: widget.load,
        save: widget.save,
        onSaved: (levels) {
          if (mounted) {
            setState(() {
              _levels = levels;
              _failed = false;
            });
          }
          Navigator.of(sheet).pop();
        },
      ),
    );
    if (mounted && _failed) await _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final levels = _levels;
    return SettingsRow(
      icon: Icons.person_off_rounded,
      color: AppColors.coral,
      title: AppStrings.absenceAlertSettings,
      help: levels != null
          ? AppStrings.absenceAlertSummary(levels)
          : _failed
              ? AppStrings.absenceAlertNotLoaded
              : '…',
      onTap: _open,
    );
  }
}

/// Admin only: the numbers of Saturdays in a row at which the servants of a
/// class are alerted that a child is absent ("2,3"). Stored on the server
/// (`absence_alert_levels`); the database checks the format as well.
class AbsenceAlertTile extends StatefulWidget {
  const AbsenceAlertTile({super.key, this.load, this.save, this.onSaved});

  /// Replaceable in tests.
  final Future<String?> Function()? load;
  final Future<void> Function(String levels)? save;

  /// Called with the new levels once they are stored.
  final ValueChanged<List<int>>? onSaved;

  /// Parses "2, 3" or "2،3" into sorted distinct numbers, or null when it is
  /// not one to four whole numbers between 1 and 20.
  static List<int>? parseLevels(String text) {
    final cleaned = text.replaceAll('،', ',').replaceAll(RegExp(r'\s'), '');
    if (cleaned.isEmpty) return null;
    final out = <int>{};
    for (final part in cleaned.split(',')) {
      final n = int.tryParse(part);
      if (n == null || n < 1 || n > 20) return null;
      out.add(n);
    }
    if (out.isEmpty || out.length > 4) return null;
    return out.toList()..sort();
  }

  @override
  State<AbsenceAlertTile> createState() => _AbsenceAlertTileState();
}

class _AbsenceAlertTileState extends State<AbsenceAlertTile> {
  /// The offered numbers of Saturdays in a row; a stored level outside this
  /// range is offered as well, so nothing set before is lost.
  static const _offered = [1, 2, 3, 4, 5, 6, 7, 8];
  static const _maxLevels = 4;

  Set<int> _levels = {2, 3};
  bool _loading = true;
  bool _failed = false;
  String? _error;

  Future<void> _write(String levels) async {
    if (widget.save != null) return widget.save!(levels);
    try {
      await Db.client.rpc('set_app_setting',
          params: {'p_key': 'absence_alert_levels', 'p_value': levels});
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final v = await (widget.load ?? _readLevels)();
      if (!mounted) return;
      setState(() {
        _levels = _levelsOf(v).toSet();
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _toggle(int n) {
    setState(() {
      if (_levels.contains(n)) {
        _levels = {..._levels}..remove(n);
        _error = null;
      } else if (_levels.length >= _maxLevels) {
        _error = 'اختر حتى $_maxLevels أعداد فقط';
      } else {
        _levels = {..._levels, n};
        _error = null;
      }
    });
  }

  /// "2 و3 سبوت متتالية" for the sentence under the chips.
  String get _summary {
    final sorted = _levels.toList()..sort();
    return sorted.join(' و');
  }

  Future<void> _submit() async {
    if (_levels.isEmpty) {
      setState(() => _error = 'اختر عددًا واحدًا على الأقل');
      return;
    }
    final levels = _levels.toList()..sort();
    final saved = await Ui.runGuarded(
      context,
      () => _write(levels.join(',')),
      successMessage: AppStrings.saved,
    );
    if (saved && mounted) widget.onSaved?.call(levels);
  }

  @override
  Widget build(BuildContext context) {
    return _loading
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : _failed
            ? Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() => _loading = true);
                    _fetch();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text(AppStrings.retry),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'اختر بعد كام سبت غياب متتالي يوصل تنبيه لخدام الفصل',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final n
                          in ({..._offered, ..._levels}.toList()..sort()))
                        FilterChip(
                          label: Text(n == 1 ? 'سبت واحد' : '$n سبوت'),
                          selected: _levels.contains(n),
                          onSelected: (_) => _toggle(n),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_error != null)
                    Text(_error!,
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.danger))
                  else if (_levels.isNotEmpty)
                    Text(
                      'هيوصل تنبيه لما المخدوم يغيب $_summary '
                      '${_levels.length == 1 && _levels.first == 1 ? 'سبت' : 'سبوت'} متتالية.',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _submit,
                    child: const Text(AppStrings.save),
                  ),
                ],
              );
  }
}
