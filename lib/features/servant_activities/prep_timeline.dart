import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/models/servant_activity.dart';
import '../../data/repositories/servant_activity_repository.dart';
import 'prep_review_sheet.dart';

/// Reads a prep's timeline, oldest first.
typedef PrepEventsLoader = Future<List<PrepEvent>> Function(String prepId);

/// Everything that happened to a prep: every comment, each time it was sent
/// again and the acceptance, oldest first. Nothing at all for a prep nobody
/// answered yet. When it cannot be read (offline), the latest comment is shown
/// with «حاول تاني».
class PrepTimeline extends StatefulWidget {
  const PrepTimeline({
    super.key,
    required this.prep,
    this.load,
    this.compact = false,
  });

  final LessonPrep prep;
  final PrepEventsLoader? load;

  /// One row, «التعليقات (3)» over the latest one, that unfolds in place (the
  /// review sheet, where the files need the room). Nothing when no comment was
  /// ever written: the status line already says what happened.
  final bool compact;

  @override
  State<PrepTimeline> createState() => _PrepTimelineState();
}

class _PrepTimelineState extends State<PrepTimeline> {
  late Future<List<PrepEvent>> _events = _read();

  Future<List<PrepEvent>> _read() async =>
      (widget.load ?? const ServantActivityRepository().prepEvents)(
        widget.prep.id,
      );

  String get _latest => widget.prep.adminComment?.trim() ?? '';

  bool _open = false;

  Widget _fold(List<PrepEvent> events) {
    final written = [
      for (final e in events)
        if (e.body != null && e.kind != 'assigned' && e.kind != 'reassigned')
          e.body!,
    ];
    if (events.isEmpty) written.add(_latest);
    if (written.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: AppColors.sky.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: _open,
              child: InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.forum_rounded,
                          size: 20, color: AppColors.sky),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.prepComments(written.length),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            // The latest one reads without a tap.
                            if (!_open)
                              Text(
                                written.last,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                          ],
                        ),
                      ),
                      Icon(
                        _open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_open)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (events.isEmpty) _Body(_latest),
                    for (final (i, e) in events.indexed) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _Entry(e),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<PrepEvent>>(
      future: _events,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(minHeight: 2),
          );
        }
        final events = snapshot.data ?? const <PrepEvent>[];
        if (events.isEmpty && _latest.isEmpty) return const SizedBox.shrink();
        // Unread: shown in full, with the latest comment and «retry».
        if (widget.compact && !snapshot.hasError) return _fold(events);
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SectionCard(
            title: AppStrings.prepTimelineTitle,
            icon: Icons.forum_rounded,
            accent: AppColors.sky,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (events.isEmpty) _Body(_latest),
                if (snapshot.hasError) ...[
                  const SizedBox(height: 8),
                  const Text(
                    AppStrings.prepHistoryFailed,
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        _events = _read();
                      }),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text(AppStrings.retry),
                    ),
                  ),
                ],
                for (final (i, e) in events.indexed) ...[
                  if (i > 0) const SizedBox(height: 14),
                  _Entry(e),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.event);

  final PrepEvent event;

  @override
  Widget build(BuildContext context) {
    // The same colour and icon as the status each step leads to.
    final status = switch (event.kind) {
      'accepted' => 'accepted',
      'resent' || 'submitted' || 'assigned' || 'reassigned' => 'pending',
      _ => 'commented',
    };
    final label = switch (event.kind) {
      'accepted' => AppStrings.prepEventAccepted,
      'resent' => AppStrings.prepEventResent,
      'submitted' => AppStrings.prepEventSubmitted,
      'assigned' => AppStrings.prepEventAssigned,
      'reassigned' => AppStrings.prepEventReassigned,
      _ => AppStrings.prepEventComment,
    };
    final color = prepStatusColor(status);
    final details = [
      if (event.authorName.isNotEmpty) event.authorName,
      if (event.createdAt != null)
        AppDateUtils.formatDateTime(event.createdAt!),
    ].join(' • ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(prepStatusIcon(status), size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.readable(color),
                ),
              ),
              if (details.isNotEmpty)
                Text(
                  details,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              if (event.body != null) ...[
                const SizedBox(height: 6),
                _Body(event.body!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.sky.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: const TextStyle(fontSize: 14, height: 1.6)),
    );
  }
}
