import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/async_section.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';

/// Admin: pick the servant who leads the activity (or none). True when the
/// leader was changed.
Future<bool> showLeaderPicker(
  BuildContext context, {
  required String eventId,
  required EventHubRepository repo,
  String? currentId,
}) async {
  final changed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _LeaderSheet(
      eventId: eventId,
      repo: repo,
      currentId: currentId,
    ),
  );
  return changed ?? false;
}

class _LeaderSheet extends StatelessWidget {
  const _LeaderSheet({
    required this.eventId,
    required this.repo,
    required this.currentId,
  });

  final String eventId;
  final EventHubRepository repo;
  final String? currentId;

  Future<void> _set(BuildContext context, String? servantId) async {
    final nav = Navigator.of(context);
    final ok =
        await Ui.runGuarded(context, () => repo.setLeader(eventId, servantId));
    if (ok && nav.mounted) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(AppStrings.eventPickLeader,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Text(AppStrings.eventLeaderHint,
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
          Flexible(
            child: AsyncSection<List<HubServant>>(
              load: repo.servants,
              enableRefresh: false,
              builder: (context, servants, _) => ListView(
                shrinkWrap: true,
                children: [
                  if (currentId != null)
                    ListTile(
                      leading: const Icon(Icons.person_off_outlined),
                      title: const Text(AppStrings.eventNoLeaderOption),
                      onTap: () => _set(context, null),
                    ),
                  for (final s in servants)
                    ListTile(
                      leading: Icon(
                        s.id == currentId
                            ? Icons.star_rounded
                            : Icons.person_outline,
                        color: s.id == currentId ? AppColors.gold : null,
                      ),
                      title: Text(s.name),
                      onTap:
                          s.id == currentId ? null : () => _set(context, s.id),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
