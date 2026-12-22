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
import '../lessons/lesson_materials_sheet.dart' show MaterialDraft;
import '../servant_activities/prep_files.dart';
import '../servant_activities/prep_timeline.dart';
import 'event_look.dart';
import 'event_prep_aids.dart';
import 'responsibility_sheets.dart' show pickServants;

/// أمين الخدمة asks one or more servants for a spiritual prep (one shared
/// prep): a topic (or a chip), what is wanted, who, and by when.
Future<void> showAssignPrepSheet(
  BuildContext context, {
  required Event event,
  required EventHubRepository repo,
  required VoidCallback onDone,
}) =>
    showEventSheet(
        context, _AssignPrepSheet(event: event, repo: repo, onDone: onDone));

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

  /// «وسائل الإيضاح» to attach, saved once the prep exists.
  final _aids = <MaterialDraft>[];

  Future<void> _addAid() async {
    final draft = await pickPrepAid(context);
    if (draft != null && mounted) setState(() => _aids.add(draft));
  }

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
    var failed = 0;
    final ok = await Ui.runGuarded(
      context,
      () async {
        final id = await widget.repo.assignPrep(
          eventId: widget.event.id,
          servantIds: _who.toList(),
          title: _title.text.trim(),
          brief: brief.isEmpty ? null : brief,
          due: _due,
        );
        // The prep is asked already: an aid that fails is added again from
        // the prep, it does not undo the request.
        for (final a in _aids) {
          try {
            a.file != null
                ? await widget.repo.addPrepAidFile(id,
                    title: a.title, file: a.file!, fromManager: true)
                : await widget.repo.addPrepAidLink(id,
                    title: a.title, url: a.url!, fromManager: true);
          } catch (_) {
            failed++;
          }
        }
      },
    );
    if (!ok || !mounted) return;
    widget.onDone();
    if (failed > 0) Ui.error(context, AppStrings.prepAidsUploadFailed(failed));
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
          const SizedBox(height: 10),
          const Text(AppStrings.materialsTitle,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          const Text(AppStrings.prepAidsDraftHint,
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          for (final a in _aids)
            DraftAidTile(
              key: ObjectKey(a),
              title: a.title,
              isLink: a.file == null,
              isPdf: (a.file?.name ?? '').toLowerCase().endsWith('.pdf'),
              onRemove: () => setState(() => _aids.remove(a)),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('prep-add-aid'),
              onPressed: _addAid,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text(AppStrings.prepAidAdd),
            ),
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
/// sends it again after a comment) and their own «وسائل الإيضاح»;
/// [canCancel] gives the admin «إلغاء الطلب» while nothing was started;
/// [canManage] attaches aids to the request; anyone else just reads it.
Future<void> showPrepSheet(
  BuildContext context, {
  required EventPrep prep,
  required EventHubRepository repo,
  required bool canSend,
  required bool canCancel,
  required VoidCallback onDone,
  bool canManage = false,
}) =>
    showEventSheet(
      context,
      _PrepSheet(
        prep: prep,
        repo: repo,
        canSend: canSend,
        canCancel: canCancel,
        canManage: canManage,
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
    this.canManage = false,
  });

  final EventPrep prep;
  final EventHubRepository repo;
  final bool canSend;
  final bool canCancel;

  /// أمين الخدمة or the activity's leader: adds and removes the aids they
  /// attach to the request.
  final bool canManage;
  final VoidCallback onDone;

  @override
  State<_PrepSheet> createState() => _PrepSheetState();
}

class _PrepSheetState extends State<_PrepSheet> {
  late EventPrep _prep = widget.prep;
  final _picked = <PickedPrepFile>[];
  (int, int)? _progress;

  /// Files sent from here are saved on the prep already; what may still be
  /// missing is telling أمين الخدمة.
  bool _uploaded = false;

  bool get _busy => _progress != null;
  bool get _hasFiles =>
      _picked.isNotEmpty || _uploaded || _prep.photos.isNotEmpty;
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
          baseName: prepFileKey(_prep.dueDate),
        ),
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = (done, total));
        },
      );
      await widget.repo.addPrepPhotos(_prep.id, result.paths);
      // Saved now, so sending again (after any failure below) must not upload
      // them a second time: only the failed ones stay picked.
      _picked
        ..clear()
        ..addAll(result.failed);
      if (result.paths.isNotEmpty) {
        _uploaded = true;
        widget.onDone();
      }
      if (result.failed.isNotEmpty) {
        if (!mounted) return;
        setState(() {});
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
    setState(() => _prep = _prep.copyWith(photos: [
          for (final p in _prep.photos)
            if (p.id != photo.id) p,
        ]));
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
    final ok =
        await Ui.runGuarded(context, () => widget.repo.cancelPrep(_prep.id));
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                _header(prep),
                if ((prep.brief ?? '').isNotEmpty) _brief(prep.brief!),
                if (prep.status != EventPrepStatus.assigned)
                  PrepTimeline(
                    prep: prep.toLessonPrep(),
                    load: widget.repo.prepEvents,
                  ),
                PrepAidsSection(
                  prep: prep,
                  repo: widget.repo,
                  canManage: widget.canManage,
                  canAddOwn: widget.canSend && prep.isOpenForServant,
                  onChanged: (aids) {
                    _prep = _prep.copyWith(aids: aids);
                    widget.onDone();
                  },
                ),
                if (widget.canSend)
                  ..._files(prep)
                else if (prep.photos.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('${AppStrings.prepFilesTitle}: ${prep.photos.length}',
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.muted)),
                ],
                ..._adminActions(prep),
              ],
            ),
          ),
          if (widget.canSend) _sendBar(),
        ],
      ),
    );
  }

  /// The topic, its state, who it is asked of and by when.
  Widget _header(EventPrep prep) {
    final color = eventPrepStatusColor(prep.status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.navyTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.auto_stories_rounded,
                  color: AppColors.navy, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(prep.title,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          height: 1.3)),
                  const SizedBox(height: 4),
                  EventChip(
                    label: eventPrepStatusLabel(prep.status),
                    icon: eventPrepStatusIcon(prep.status),
                    color: AppColors.readable(color),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (prep.servantName.isNotEmpty)
              EventChip(
                label: prep.servantName,
                icon: Icons.person_outline_rounded,
                color: AppColors.navy,
              ),
            if (prep.dueDate != null) ...[
              EventChip(
                label:
                    '${AppStrings.prepDueLabel}: ${AppDateUtils.formatDate(prep.dueDate!)}',
                icon: Icons.event_outlined,
                color: AppColors.muted,
              ),
              DueTag(due: prep.dueDate!, open: prep.isOpenForServant),
            ],
          ],
        ),
      ],
    );
  }

  /// What أمين الخدمة asked for.
  Widget _brief(String brief) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: AppColors.goldTint,
            borderRadius: BorderRadius.circular(14),
            border: const BorderDirectional(
              start: BorderSide(color: AppColors.gold, width: 4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.sticky_note_2_outlined,
                      size: 16, color: AppColors.goldText),
                  SizedBox(width: 6),
                  Text(AppStrings.prepBriefTitle,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldText)),
                ],
              ),
              const SizedBox(height: 4),
              Text(brief, style: const TextStyle(fontSize: 14, height: 1.55)),
            ],
          ),
        ),
      );

  /// The send button, kept in reach under the scrolling content.
  Widget _sendBar() {
    final ready = _hasFiles && !_busy;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: AppColors.navy.withValues(alpha: 0.08)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_hasFiles)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 15, color: AppColors.muted),
                    SizedBox(width: 5),
                    Flexible(
                      child: Text(AppStrings.prepSendNeedsFile,
                          style:
                              TextStyle(fontSize: 12, color: AppColors.muted)),
                    ),
                  ],
                ),
              ),
            FilledButton(
              onPressed: ready ? _send : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_busy)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  else
                    const Icon(Icons.send_rounded, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _busy
                          ? AppStrings.prepUploadProgress(
                              _progress!.$1, _progress!.$2)
                          : (_resend
                              ? AppStrings.prepResend
                              : AppStrings.prepFulfilSend),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _adminActions(EventPrep prep) => [
        if (widget.canCancel &&
            (prep.status == EventPrepStatus.assigned ||
                prep.status == EventPrepStatus.commented)) ...[
          const SizedBox(height: 16),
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
      ];

  Future<List<dynamic>> _pickPdf() async {
    final f = await PhotoService.pickPdf();
    return f == null ? [] : [f];
  }

  List<Widget> _files(EventPrep prep) => [
        const SizedBox(height: 18),
        PrepSectionTitle(
          icon: Icons.upload_file_rounded,
          title: AppStrings.prepFilesTitle,
          count: prep.photos.length + _picked.length,
        ),
        const SizedBox(height: 8),
        if (!_hasFiles)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.navyTint.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.navy.withValues(alpha: 0.12)),
            ),
            child: const Column(
              children: [
                Icon(Icons.cloud_upload_outlined,
                    size: 30, color: AppColors.navyLight),
                SizedBox(height: 6),
                Text(AppStrings.prepNoFilesYet,
                    style:
                        TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                SizedBox(height: 2),
                Text(AppStrings.prepFilesHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
        for (final f in prep.photos)
          _fileRow(
            icon: f.storagePath.toLowerCase().endsWith('.pdf')
                ? Icons.picture_as_pdf_rounded
                : Icons.image_rounded,
            color: f.storagePath.toLowerCase().endsWith('.pdf')
                ? AppColors.danger
                : AppColors.success,
            title: f.storagePath.toLowerCase().endsWith('.pdf')
                ? AppStrings.pdfFile
                : AppStrings.picture,
            onRemove: _busy ? null : () => _removeStored(f),
          ),
        for (final f in _picked)
          _fileRow(
            icon: f.isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
            color: f.isPdf ? AppColors.danger : AppColors.success,
            title: f.file.name,
            subtitle: '${AppStrings.prepNewFiles} · ${sizeLabel(f.size)}',
            onRemove: _busy ? null : () => setState(() => _picked.remove(f)),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            _pickTile(
              icon: Icons.photo_camera_outlined,
              label: AppStrings.prepCamera,
              onTap: () => _add(() => PhotoService.pickMultiple(camera: true)),
            ),
            const SizedBox(width: 8),
            _pickTile(
              icon: Icons.photo_library_outlined,
              label: AppStrings.prepPhotos,
              onTap: () => _add(() => PhotoService.pickMultiple()),
            ),
            const SizedBox(width: 8),
            _pickTile(
              icon: Icons.picture_as_pdf_outlined,
              label: AppStrings.prepPdf,
              onTap: () => _add(_pickPdf),
            ),
          ],
        ),
      ];

  Widget _fileRow({
    required IconData icon,
    required Color color,
    required String title,
    String? subtitle,
    VoidCallback? onRemove,
  }) =>
      Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 2, 6),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.navy.withValues(alpha: 0.10)),
        ),
        child: Row(
          children: [
            FileKindBadge(icon: icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                  if (subtitle != null)
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 11.5, color: AppColors.muted)),
                ],
              ),
            ),
            IconButton(
              tooltip: AppStrings.delete,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: onRemove,
            ),
          ],
        ),
      );

  /// One way to add files: camera, gallery or PDF.
  Widget _pickTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) =>
      Expanded(
        child: Material(
          color: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppColors.navy.withValues(alpha: 0.18)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _busy ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 24, color: AppColors.navy),
                  const SizedBox(height: 4),
                  Text(label,
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy)),
                ],
              ),
            ),
          ),
        ),
      );
}
