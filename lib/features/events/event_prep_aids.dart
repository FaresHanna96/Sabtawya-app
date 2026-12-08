import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/image_viewer.dart';
import '../../data/models/event_hub.dart';
import '../../data/repositories/event_hub_repository.dart';
import '../../data/services/photo_service.dart';
import '../../data/supabase/db.dart';
import '../lessons/lesson_materials_sheet.dart'
    show AddMaterialDialog, MaterialDraft;

/// Opens an aid: a link in the browser, a PDF from a signed link, a picture
/// full screen.
Future<void> openPrepAid(BuildContext context, EventPrepAid aid) async {
  if (aid.isLink) {
    final uri = Uri.tryParse(aid.url ?? '');
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
    return;
  }
  final url = await PhotoService.signedUrl(
      bucket: Db.bucketServantSubmissions, path: aid.storagePath);
  if (!context.mounted) return;
  if (url == null) {
    Ui.info(context, AppStrings.materialUnavailable);
    return;
  }
  if (aid.isPdf) {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } else {
    await showZoomableImage(context, url);
  }
}

IconData _aidIcon({required bool isLink, required bool isPdf}) => isLink
    ? Icons.link_rounded
    : isPdf
        ? Icons.picture_as_pdf_outlined
        : Icons.image_outlined;

Color _aidColor({required bool isLink, required bool isPdf}) => isLink
    ? AppColors.sky
    : isPdf
        ? AppColors.danger
        : AppColors.success;

/// Asks for a link or a file and its title.
Future<MaterialDraft?> pickPrepAid(BuildContext context) =>
    showDialog<MaterialDraft>(
      context: context,
      builder: (_) => const AddMaterialDialog(),
    );

/// A prep's «وسائل الإيضاح» in two groups: what أمين الخدمة / the leader
/// attached ([canManage] adds and removes those) and the servant's own
/// ([canAddOwn] while the prep is theirs to work on). A group shows when it
/// has aids or the viewer can add to it.
class PrepAidsSection extends StatefulWidget {
  const PrepAidsSection({
    super.key,
    required this.prep,
    required this.repo,
    required this.canManage,
    required this.canAddOwn,
    this.onChanged,
  });

  final EventPrep prep;
  final EventHubRepository repo;
  final bool canManage;
  final bool canAddOwn;
  final ValueChanged<List<EventPrepAid>>? onChanged;

  @override
  State<PrepAidsSection> createState() => _PrepAidsSectionState();
}

class _PrepAidsSectionState extends State<PrepAidsSection> {
  late List<EventPrepAid> _aids = widget.prep.aids;

  void _set(List<EventPrepAid> aids) {
    setState(() => _aids = aids);
    widget.onChanged?.call(aids);
  }

  Future<void> _add({required bool fromManager}) async {
    final draft = await pickPrepAid(context);
    if (draft == null || !mounted) return;
    EventPrepAid? saved;
    final ok = await Ui.runGuarded(
      context,
      () async {
        saved = draft.file != null
            ? await widget.repo.addPrepAidFile(widget.prep.id,
                title: draft.title, file: draft.file!, fromManager: fromManager)
            : await widget.repo.addPrepAidLink(widget.prep.id,
                title: draft.title, url: draft.url!, fromManager: fromManager);
      },
      successMessage: AppStrings.materialAdded,
    );
    if (!ok || !mounted || saved == null) return;
    _set([..._aids, saved!]);
  }

  Future<void> _remove(EventPrepAid aid) async {
    final yes = await Ui.confirm(
      context,
      title: AppStrings.prepAidRemove,
      message: aid.title,
      confirmLabel: AppStrings.delete,
      destructive: true,
    );
    if (!yes || !mounted) return;
    final ok =
        await Ui.runGuarded(context, () => widget.repo.removePrepAid(aid));
    if (!ok || !mounted) return;
    _set([
      for (final a in _aids)
        if (a.id != aid.id) a,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final manager = [
      for (final a in _aids)
        if (a.fromManager) a
    ];
    final servant = [
      for (final a in _aids)
        if (!a.fromManager) a
    ];
    final showManager = manager.isNotEmpty || widget.canManage;
    final showServant = servant.isNotEmpty || widget.canAddOwn;
    if (!showManager && !showServant) return const SizedBox.shrink();
    // A group's «من …» label only tells two groups apart: alone, it's noise.
    final both = showManager && showServant;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      alignment: Alignment.topCenter,
      child: Column(
        key: const Key('prep-aids'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 18),
          PrepSectionTitle(
            icon: Icons.collections_bookmark_outlined,
            title: AppStrings.materialsTitle,
            count: _aids.length,
          ),
          if (showManager)
            _group(
              key: const Key('prep-aids-manager'),
              label: both ? AppStrings.prepAidsFromManager : null,
              aids: manager,
              canEdit: widget.canManage,
              onAdd: () => _add(fromManager: true),
            ),
          if (showServant)
            _group(
              key: const Key('prep-aids-servant'),
              label: both ? AppStrings.prepAidsFromServant : null,
              aids: servant,
              canEdit: widget.canAddOwn,
              onAdd: () => _add(fromManager: false),
            ),
        ],
      ),
    );
  }

  Widget _group({
    required Key key,
    required String? label,
    required List<EventPrepAid> aids,
    required bool canEdit,
    required VoidCallback onAdd,
  }) =>
      Padding(
        key: key,
        padding: const EdgeInsets.only(top: 8),
        // A Material, not a coloured box: the rows' ink shows on it.
        child: Material(
          color: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppColors.navy.withValues(alpha: 0.10)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (label != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 8, 2),
                    child: Text(label,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted)),
                  ),
                for (final a in aids)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6, end: 2),
                    child: PrepAidTile(
                      aid: a,
                      onOpen: () => openPrepAid(context, a),
                      onRemove: canEdit ? () => _remove(a) : null,
                    ),
                  ),
                if (canEdit) ...[
                  if (aids.isNotEmpty) const SizedBox(height: 4),
                  _AddAidRow(onTap: onAdd, empty: aids.isEmpty),
                ],
              ],
            ),
          ),
        ),
      );
}

/// The whole-width «إضافة وسيلة إيضاح» row of a group. With no aids yet it
/// also says what can be added.
class _AddAidRow extends StatelessWidget {
  const _AddAidRow({required this.onTap, required this.empty});

  final VoidCallback onTap;
  final bool empty;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.navyTint,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: 10, vertical: empty ? 10 : 6),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.add_rounded,
                      size: 20, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(AppStrings.prepAidAdd,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy)),
                      if (empty)
                        const Text(AppStrings.prepAidAddHint,
                            style: TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// A section heading of a prep sheet: an icon, a title and, when there are
/// any, how many items it holds.
class PrepSectionTitle extends StatelessWidget {
  const PrepSectionTitle({
    super.key,
    required this.icon,
    required this.title,
    this.count = 0,
  });

  final IconData icon;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.navyTint,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: AppColors.navy),
          ),
          const SizedBox(width: 8),
          Text(title,
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
          if (count > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('$count',
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
            ),
          ],
        ],
      );
}

/// One aid: its kind's icon and its title; tapping opens it.
class PrepAidTile extends StatelessWidget {
  const PrepAidTile({
    super.key,
    required this.aid,
    this.onOpen,
    this.onRemove,
  });

  final EventPrepAid aid;
  final VoidCallback? onOpen;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => DraftAidTile(
        title: aid.title,
        isLink: aid.isLink,
        isPdf: aid.isPdf,
        onTap: onOpen,
        onRemove: onRemove,
      );
}

/// A file's kind (picture, PDF, link) as a tinted rounded square.
class FileKindBadge extends StatelessWidget {
  const FileKindBadge({super.key, required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: color),
      );
}

/// The row of an aid, saved or still a draft.
class DraftAidTile extends StatelessWidget {
  const DraftAidTile({
    super.key,
    required this.title,
    required this.isLink,
    required this.isPdf,
    this.onTap,
    this.onRemove,
  });

  final String title;
  final bool isLink;
  final bool isPdf;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: FileKindBadge(
            icon: _aidIcon(isLink: isLink, isPdf: isPdf),
            color: _aidColor(isLink: isLink, isPdf: isPdf)),
        title: Text(title,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        onTap: onTap,
        trailing: onRemove == null
            ? null
            : IconButton(
                tooltip: AppStrings.delete,
                icon: const Icon(Icons.close, size: 18),
                onPressed: onRemove,
              ),
      );
}
