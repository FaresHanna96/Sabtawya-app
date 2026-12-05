import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/motion.dart';
import '../../data/models/announcement.dart';
import '../../data/repositories/announcement_repository.dart';
import 'announcement_card.dart';
import 'announcement_compose_screen.dart';
import 'announcement_reads_sheet.dart';

/// أمين الخدمة's announcements: what was sent, to whom, and how many read it.
/// Tapping one shows who has and has not read it, with a WhatsApp nudge for
/// those who have not.
class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key, this.openId});

  /// Opened at once when it is in the list (a notice about its answers).
  final String? openId;

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  static const _repository = AnnouncementRepository();
  final _sectionKey = GlobalKey<AsyncSectionState<List<Announcement>>>();
  bool _opened = false;

  /// Opens [AnnouncementsScreen.openId] once, after the list first shows.
  void _openRequested(List<Announcement> items) {
    final id = widget.openId;
    if (_opened || id == null) return;
    _opened = true;
    final a = items.where((a) => a.id == id).firstOrNull;
    if (a == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showReads(a);
    });
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _compose() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const AnnouncementComposeScreen(),
      ),
    );
    if (sent == true) await _reload();
  }

  Future<void> _showReads(Announcement a) async {
    final delete = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => AnnouncementReadsSheet(
        announcement: a,
        load: () => _repository.reads(a.id),
        loadAnswers: () => _repository.answers(a.id),
        remind: () => _repository.remind(a.id),
      ),
    );
    if (delete == true && mounted) await _delete(a);
  }

  Future<void> _delete(Announcement a) async {
    final yes = await Ui.confirm(
      context,
      title: AppStrings.deleteAnnouncement,
      message: AppStrings.confirmDeleteAnnouncement,
      confirmLabel: AppStrings.deleteAnnouncement,
      destructive: true,
    );
    if (!yes || !mounted) return;
    final ok = await Ui.runGuarded(context, () => _repository.delete(a.id));
    if (ok) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.announcementsTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _compose,
        icon: const Icon(Icons.campaign_rounded),
        label: const Text(AppStrings.newAnnouncement),
      ),
      body: SafeArea(
        child: AsyncSection<List<Announcement>>(
          key: _sectionKey,
          load: _repository.sent,
          builder: (context, items, reload) {
            _openRequested(items);
            if (items.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 60),
                  EmptyState(
                    icon: Icons.campaign_outlined,
                    title: AppStrings.noAnnouncements,
                    body: AppStrings.noAnnouncementsBody,
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) => FadeSlideIn(
                index: i,
                child: AnnouncementCard(
                  announcement: items[i],
                  onTap: () => _showReads(items[i]),
                  onDelete: () => _delete(items[i]),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
