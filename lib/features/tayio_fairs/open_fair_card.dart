import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/tayio_fair.dart';
import '../../data/repositories/tayio_fair_repository.dart';
import '../../state/session_controller.dart';
import 'fair_screen.dart';

/// The open معرض (if any) and how many came so far.
typedef OpenFairInfo = (TayioFair?, int);

/// On the home, while a معرض is open: its name, that it is today only, how
/// many were recorded, and a way in. Nothing otherwise, and nothing when it can't load.
class OpenFairCard extends StatefulWidget {
  const OpenFairCard({super.key, this.load, this.today, this.reloadToken});

  final Future<OpenFairInfo> Function()? load;
  final DateTime? today;

  /// Changes when the home reloads.
  final Object? reloadToken;

  @override
  State<OpenFairCard> createState() => _OpenFairCardState();
}

class _OpenFairCardState extends State<OpenFairCard> {
  OpenFairInfo _info = (null, 0);

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(OpenFairCard old) {
    super.didUpdateWidget(old);
    if (old.reloadToken != widget.reloadToken) _fetch();
  }

  Future<OpenFairInfo> _default() async {
    final yearId = context.read<SessionController>().currentYear?.id;
    if (yearId == null) return (null, 0);
    const repo = TayioFairRepository();
    final (fairs, came) = await (
      repo.listFairs(yearId: yearId),
      repo.cameCounts(yearId: yearId)
    ).wait;
    for (final f in fairs) {
      if (f.statusOn(_today) == FairStatus.open) return (f, came[f.id] ?? 0);
    }
    return (null, 0);
  }

  Future<void> _fetch() async {
    try {
      final info = await (widget.load ?? _default)();
      if (mounted) setState(() => _info = info);
    } catch (_) {
      // A home card that fails just stays away.
    }
  }

  @override
  Widget build(BuildContext context) {
    final (fair, came) = _info;
    if (fair == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: AppColors.goldTint,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => FairScreen(fairId: fair.id),
            ));
            await _fetch();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.gold, width: 1.5),
            ),
            child: Row(
              children: [
                const Text('🎁', style: TextStyle(fontSize: 24)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fair.name,
                          style: const TextStyle(
                              fontSize: 14.5,
                              height: 1.4,
                              fontWeight: FontWeight.w800)),
                      Text(
                        '${AppStrings.fairOpenToday} · '
                        '${AppStrings.homeFairRecorded(came)}',
                        style: const TextStyle(
                            fontSize: 12, height: 1.4, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(AppStrings.homeFairRecord,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.readable(AppColors.gold))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
