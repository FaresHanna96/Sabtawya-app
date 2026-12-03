import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../data/models/announcement.dart';
import '../../data/repositories/announcement_repository.dart';
import 'answer_tile.dart';

/// The question under an announcement's text: choose with one tap, change it
/// until it closes. Shows nothing for an announcement without one.
class AnnouncementPollView extends StatefulWidget {
  const AnnouncementPollView({
    super.key,
    required this.load,
    required this.answer,
  });

  /// For the announcement [id].
  factory AnnouncementPollView.of(String id) {
    const repository = AnnouncementRepository();
    return AnnouncementPollView(
      load: () => repository.poll(id),
      answer: (choices) => repository.answer(id, choices),
    );
  }

  final Future<AnnouncementPoll?> Function() load;
  final Future<AnnouncementPoll> Function(Set<int> choices) answer;

  @override
  State<AnnouncementPollView> createState() => _AnnouncementPollViewState();
}

class _AnnouncementPollViewState extends State<AnnouncementPollView> {
  AnnouncementPoll? _poll;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final poll = await widget.load();
      if (mounted) setState(() => _poll = poll);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _tap(int i) async {
    final choices = _poll?.tapped(i);
    if (choices == null || _saving) return;
    if (!ConnectivityService.instance.isOnline) {
      Ui.info(context, AppStrings.pollNeedsConnection);
      return;
    }
    setState(() => _saving = true);
    AnnouncementPoll? next;
    await Ui.runGuarded(context, () async {
      next = await widget.answer(choices);
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      _poll = next ?? _poll;
    });
  }

  String _hint(AnnouncementPoll poll) {
    final closes = poll.closesAt;
    return [
      if (poll.multi) AppStrings.pollTapMany,
      closes == null
          ? AppStrings.pollOpen
          : AppStrings.pollOpenUntil(AppDateUtils.formatDateTime(closes)),
    ].join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          AppStrings.pollLoadFailed,
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      );
    }
    final poll = _poll;
    if (poll == null) return const SizedBox.shrink();
    final total = poll.counts.fold<int>(0, (s, c) => s + c);
    // «تأكيد حضور» keeps its colours and icons.
    final rsvp = poll.options.join('|') == AppStrings.rsvpChoices.join('|');
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            poll.closed
                ? AppStrings.pollClosed
                : poll.mine.isEmpty
                    ? AppStrings.pollTapToAnswer
                    : AppStrings.pollAnswered,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < poll.options.length; i++)
            AnswerTile(
              label: poll.options[i],
              count: poll.counts[i],
              total: total,
              chosen: poll.mine.contains(i),
              icon: rsvp ? rsvpLook(i).$1 : null,
              color: rsvp ? rsvpLook(i).$2 : AppColors.navy,
              onTap: poll.closed || _saving ? null : () => _tap(i),
            ),
          if (!poll.closed)
            Text(
              _hint(poll),
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
        ],
      ),
    );
  }
}
