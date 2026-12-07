import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/date_picker.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';
import '../../data/models/servant_activity.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../data/services/photo_service.dart';
import '../../data/supabase/db.dart';
import '../servant_activities/prep_files.dart';
import '../servant_activities/prep_timeline.dart';
import 'responsibility_sheets.dart' show pickServants;

Future<void> _sheet(BuildContext context, Widget child) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => child,
    );

/// أمين الخدمة asks one or more servants for a spiritual prep (one shared
/// prep): a topic (or a chip), what is wanted, who, and by when.
Future<void> showAssignPrepSheet(
  BuildContext context, {
  required Event event,
  required EventHubRepository repo,
  required VoidCallback onDone,
}) =>
    _sheet(context, _AssignPrepSheet(event: event, repo: repo, onDone: onDone));

class _AssignPrepSheet extends StatefulWidget {
  const _AssignPrepSheet(
      {required this.event, required this.repo, required this.onDone});

  final Event event;
  final EventHubRepository repo;
  final VoidCallback onDone;

  @override
  State<_AssignPrepSheet> createState() => _AssignPrepSheetState();
}

class _AssignPrepSheetState extends State<_AssignPrepSheet> {
  final _title = TextEditingController();
  final _brief = TextEditingController();
  late final Future<List<HubServant>> _servants = widget.repo.servants();
  final _who = <String>{};
  DateTime? _due;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _brief.dispose();
    super.dispose();
  }

  bool get _valid => _title.text.trim().isNotEmpty && _who.isNotEmpty;

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final d = await pickDate(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: widget.event.eventDate.isAfter(now)
          ? widget.event.eventDate
          : DateTime(now.year + 2),
      helpText: AppStrings.prepDueLabel,
    );
    if (d != null && mounted) setState(() => _due = d);
  }

  Future<void> _save() async {
    final brief = _brief.text.trim();
    final ok = await Ui.runGuarded(
      context,
      () => widget.repo.assignPrep(
        eventId: widget.event.id,
        servantIds: _who.toList(),
        title: _title.text.trim(),
        brief: brief.isEmpty ? null : brief,
        due: _due,
      ),
    );
    if (!ok || !mounted) return;
    widget.onDone();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          const Text(AppStrings.prepsAdd,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('prep-title'),
            controller: _title,
            decoration: const InputDecoration(
              labelText: AppStrings.prepTopicLabel,
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final t in AppStrings.prepTopics)
                ActionChip(
                  label: Text(t, style: const TextStyle(fontSize: 12)),
                  onPressed: () => setState(() => _title.text = t),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _brief,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: AppStrings.prepBriefLabel,
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          const Text(AppStrings.prepWho,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          FutureBuilder<List<HubServant>>(
            future: _servants,
            builder: (context, snap) {
              if (snap.hasError) return const Text(AppStrings.loadFailed);
              if (!snap.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Wrap(
                spacing: 6,
                children: [
                  for (final s in snap.data!)
                    FilterChip(
                      label: Text(s.name),
                      selected: _who.contains(s.id),
                      onSelected: (on) => setState(
                          () => on ? _who.add(s.id) : _who.remove(s.id)),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDue,
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(_due == null
                      ? AppStrings.jobNoDue
                      : '${AppStrings.prepDueLabel}: ${AppDateUtils.formatDate(_due!)}'),
                ),
              ),
              if (_due != null)
                IconButton(
                  tooltip: AppStrings.delete,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _due = null),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _valid ? _save : null,
            child: const Text(AppStrings.prepAssignSave),
          ),
        ],
      ),
    );
  }
}

/// A prep's sheet. Any servant it is asked of adds files and sends it (or
/// sends it again after a comment); [canCancel] gives the admin «إلغاء الطلب»
/// while nothing was started; anyone else just reads it.
Future<void> showPrepSheet(
  BuildContext context, {
  required EventPrep prep,
  required EventHubRepository repo,
  required bool canSend,
  required bool canCancel,
  required VoidCallback onDone,
}) =>
    _sheet(
      context,
      _PrepSheet(
        prep: prep,
        repo: repo,
        canSend: canSend,
        canCancel: canCancel,
        onDone: onDone,
      ),
    );

class _PrepSheet extends StatefulWidget {
  const _PrepSheet({
    required this.prep,
    required this.repo,
    required this.canSend,
    required this.canCancel,
    required this.onDone,
  });

  final EventPrep prep;
  final EventHubRepository repo;
  final bool canSend;
  final bool canCancel;
  final VoidCallback onDone;

  @override
  State<_PrepSheet> createState() => _PrepSheetState();
}

class _PrepSheetState extends State<_PrepSheet> {
  late EventPrep _prep = widget.prep;
  final _picked = <PickedPrepFile>[];
  (int, int)? _progress;

  bool get _busy => _progress != null;
  bool get _hasFiles => _picked.isNotEmpty || _prep.photos.isNotEmpty;
  bool get _resend => _prep.status == EventPrepStatus.commented;

  Future<void> _add(Future<List<dynamic>> Function() pick) async {
    try {
      final files = await pick();
      final picked = [
        for (final f in files) PickedPrepFile(f, await f.readAsBytes()),
      ];
      if (mounted) setState(() => _picked.addAll(picked));
    } catch (e) {
      if (mounted) Ui.error(context, e);
    }
  }

  Future<void> _send() async {
    setState(() => _progress = (0, _picked.length));
    try {
      final result = await uploadPrepFiles(
        files: List.of(_picked),
        upload: (f) => PhotoService.upload(
          bucket: Db.bucketServantSubmissions,
          ownerId: _prep.id,
          file: f.file,
        ),
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = (done, total));
        },
      );
      await widget.repo.addPrepPhotos(_prep.id, result.paths);
      if (result.failed.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _picked
            ..clear()
            ..addAll(result.failed);
        });
        Ui.error(context, AppStrings.uploadFailedSome(result.failed.length));
        return;
      }
      await widget.repo.submitPrep(_prep.id);
      if (!mounted) return;
      widget.onDone();
      Ui.success(context, AppStrings.submittedSuccessfully);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) Ui.error(context, e);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _removeStored(LessonPrepPhoto photo) async {
    final yes = await Ui.confirm(
      context,
      title: AppStrings.removeFileTitle,
      confirmLabel: AppStrings.delete,
      destructive: true,
    );
    if (!yes || !mounted) return;
    final ok =
        await Ui.runGuarded(context, () => widget.repo.removePrepPhoto(photo));
    if (!ok || !mounted) return;
    setState(() => _prep = EventPrep(
          id: _prep.id,
          eventId: _prep.eventId,
          servants: _prep.servants,
          title: _prep.title,
          brief: _prep.brief,
          dueDate: _prep.dueDate,
          status: _prep.status,
          adminComment: _prep.adminComment,
          submittedAt: _prep.submittedAt,
          photos: [
            for (final p in _prep.photos)
              if (p.id != photo.id) p,
          ],
        ));
  }

  Future<void> _nudge() async {
    await Ui.runGuarded(context, () => widget.repo.nudgePrep(_prep.id),
        successMessage: AppStrings.prepNudged);
  }

  Future<void> _reassign() async {
    final picked = await pickServants(
      context,
      title: AppStrings.prepReassign,
      hint: AppStrings.prepReassignHint,
      servants: widget.repo.servants(),
      current: {for (final s in _prep.servants) s.id},
      multiple: true,
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final ok = await Ui.runGuarded(
      context,
      () => widget.repo.setPrepServants(_prep.id, picked),
      successMessage: AppStrings.prepReassignDone,
    );
    if (!ok || !mounted) return;
    widget.onDone();
    Navigator.of(context).pop();
  }

  Future<void> _cancel() async {
    final yes = await Ui.confirm(
      context,
      title: AppStrings.prepCancelRequest,
      message: AppStrings.prepCancelBody,
      confirmLabel: AppStrings.prepCancelRequest,
      destructive: true,
    );
    if (!yes || !mounted) return;
    final ok = await Ui.runGuarded(context, () => widget.repo.cancelPrep(_prep.id));
    if (!ok || !mounted) return;
    widget.onDone();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final prep = _prep;
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(prep.title,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            [
              if (prep.servantName.isNotEmpty) prep.servantName,
              if (prep.dueDate != null)
                '${AppStrings.prepDueLabel}: ${AppDateUtils.formatDate(prep.dueDate!)}',
            ].join(' • '),
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          if ((prep.brief ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(prep.brief!, style: const TextStyle(fontSize: 14, height: 1.5)),
          ],
          if (prep.status != EventPrepStatus.assigned)
            PrepTimeline(
              prep: prep.toLessonPrep(),
              load: widget.repo.prepEvents,
            ),
          if (widget.canSend) ..._files(prep),
          if (widget.canSend) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _hasFiles && !_busy ? _send : null,
              child: Text(_busy
                  ? AppStrings.prepUploadProgress(_progress!.$1, _progress!.$2)
                  : (_resend
                      ? AppStrings.prepResend
                      : AppStrings.prepFulfilSend)),
            ),
          ] else if (prep.photos.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('${AppStrings.prepFilesTitle}: ${prep.photos.length}',
                style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
          if (widget.canCancel &&
              (prep.status == EventPrepStatus.assigned ||
                  prep.status == EventPrepStatus.commented)) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('prep-reassign'),
              onPressed: _reassign,
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text(AppStrings.prepReassign),
            ),
          ],
          if (widget.canCancel && prep.status == EventPrepStatus.assigned) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _nudge,
              icon: const Icon(Icons.notifications_active_outlined, size: 18),
              label: const Text(AppStrings.prepNudge),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _cancel,
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text(AppStrings.prepCancelRequest),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _files(EventPrep prep) => [
        const SizedBox(height: 14),
        const Text(AppStrings.prepFilesTitle,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        if (!_hasFiles)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text(AppStrings.prepNoFilesYet,
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        for (final f in prep.photos)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.attach_file_rounded),
            title: Text(f.storagePath.split('/').last,
                overflow: TextOverflow.ellipsis),
            trailing: IconButton(
              tooltip: AppStrings.delete,
              icon: const Icon(Icons.close, size: 18),
              onPressed: _busy ? null : () => _removeStored(f),
            ),
          ),
        for (final f in _picked)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
                f.isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded),
            title: Text('${f.file.name} · ${sizeLabel(f.size)}',
                overflow: TextOverflow.ellipsis),
            subtitle: const Text(AppStrings.prepNewFiles),
            trailing: IconButton(
              tooltip: AppStrings.delete,
              icon: const Icon(Icons.close, size: 18),
              onPressed:
                  _busy ? null : () => setState(() => _picked.remove(f)),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed:
                  _busy ? null : () => _add(() => PhotoService.pickMultiple()),
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: const Text(AppStrings.prepPhotos),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _add(
                      () => PhotoService.pickMultiple(camera: true)),
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: const Text(AppStrings.prepCamera),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _add(() async {
                        final f = await PhotoService.pickPdf();
                        return f == null ? [] : [f];
                      }),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text(AppStrings.prepPdf),
            ),
          ],
        ),
      ];
}
