import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/online_action.dart';
import '../../core/utils/ui.dart';
import '../../data/models/competition.dart';
import '../../data/models/competition_setup.dart';
import '../../data/repositories/competition_repository.dart';
import '../../data/services/competition_planner.dart';
import '../../state/session_controller.dart';

/// Changes the percentages the levels of [groupId] start from. True when saved.
Future<bool> editCompetitionLevels(
    BuildContext context, String yearId, String groupId) async {
  late final CompetitionSetup setup;
  final loaded = await runOnline(
    context,
    () async => setup = await const CompetitionRepository().setup(yearId),
    offlineMessage: AppStrings.needsConnection,
    changes: false,
  );
  if (!loaded || !context.mounted) return false;
  if (!setup.groups.any((g) => g.id == groupId)) {
    Ui.info(context, AppStrings.competitionGone);
    return false;
  }
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => 
        _LevelsSheet(yearId: yearId, groupId: groupId, setup: setup),
  );
  if (saved != true) return false;
  if (context.mounted) Ui.success(context, AppStrings.saved);
  return true;
}

class _LevelsSheet extends StatefulWidget {
  const _LevelsSheet({
    required this.yearId,
    required this.groupId,
    required this.setup,
  });

  final String yearId;
  final String groupId;
  final CompetitionSetup setup;

  @override
  State<_LevelsSheet> createState() => _LevelsSheetState();
}

class _LevelsSheetState extends State<_LevelsSheet> {
  late final _levels =
      widget.setup.groups.firstWhere((g) => g.id == widget.groupId).levels;
  late final _fields = [
    for (final pct in [_levels.firstPct, _levels.secondPct, _levels.thirdPct])
      TextEditingController(text: '$pct'),
  ];

  /// Shown here: a message on the page would be behind the sheet.
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final [first, second, third] = [
      for (final f in _fields) int.tryParse(f.text.trim()) ?? 0,
    ];
    final valid =
        first <= 100 && first > second && second > third && third >= 1;
    if (!valid || !ConnectivityService.instance.isOnline) {
      setState(() => _error = valid
          ? AppStrings.needsConnection
          : AppStrings.competitionLevelsOrder);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await const CompetitionRepository().saveSetup(
        widget.yearId,
        CompetitionPlanner(widget.setup, const {}).changeGroup(
          widget.groupId,
          levels: CompetitionLevels(
              firstPct: first, secondPct: second, thirdPct: third),
        ),
      );
      if (!mounted) return;
      try {
        context.read<SessionController>().markChanged();
      } catch (_) {
        // No session above, in widget tests.
      }
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = AppFailure.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const labels = [
      AppStrings.competitionLevelFirstFrom,
      AppStrings.competitionLevelSecondFrom,
      AppStrings.competitionLevelThirdFrom,
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            AppStrings.levelsTitle,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            AppStrings.competitionLevelsHint,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (i, label) in labels.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _fields[i],
                    enabled: !_saving,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    decoration:
                        InputDecoration(labelText: label, suffixText: '%'),
                  ),
                ),
              ],
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(fontSize: 13, color: AppColors.danger),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text(AppStrings.save),
          ),
        ],
      ),
    );
  }
}
