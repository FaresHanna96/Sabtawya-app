import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../core/widgets/unsaved_changes_guard.dart';
import '../../data/models/announcement.dart';
import '../../data/models/profile.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/announcement_repository.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../state/session_controller.dart';
import 'audience_selector.dart';
import 'poll_editor.dart';
import 'servant_picker_sheet.dart';

/// Writes and sends one announcement. Pops with true once it is sent.
///
/// Sending needs a connection: an announcement queued offline would reach
/// people hours later, after it may no longer be true, so it is refused with
/// a clear message instead.
class AnnouncementComposeScreen extends StatefulWidget {
  const AnnouncementComposeScreen({super.key});

  @override
  State<AnnouncementComposeScreen> createState() =>
      _AnnouncementComposeScreenState();
}

class _AnnouncementComposeScreenState extends State<AnnouncementComposeScreen> {
  static const _repository = AnnouncementRepository();
  static const _classesRepo = ClassRepository();

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _scroll = ScrollController();
  var _audience = AnnouncementAudience.all;
  final _classIds = <String>{};
  bool _includeGeneral = false;
  PollDraft? _poll;

  /// The servants chosen by name, and the list they come from (loaded the
  /// first time it is needed).
  Set<String> _servantIds = <String>{};
  List<Profile>? _servants;
  bool _dirty = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<Profile> get _chosenPeople => [
        for (final p in _servants ?? const <Profile>[])
          if (_servantIds.contains(p.id)) p,
      ];

  /// Who the current choice reaches, in words.
  String _audienceText(List<SchoolClass> classes) => Announcement.describe(
        _audience,
        classNames: [
          for (final c in classes)
            if (_classIds.contains(c.id)) c.name,
        ],
        servantNames: [for (final p in _chosenPeople) p.fullName],
        includeGeneral: _includeGeneral,
      );

  /// The line above the send button.
  String _summary(List<SchoolClass> classes) {
    if (_audience == AnnouncementAudience.classes && _classIds.isEmpty) {
      return AppStrings.pickClassesFirst;
    }
    if (_audience == AnnouncementAudience.people && _servantIds.isEmpty) {
      return AppStrings.pickPeopleFirst;
    }
    return AppStrings.announcementGoesTo(_audienceText(classes));
  }

  void _change(VoidCallback change) => setState(() {
        change();
        _dirty = true;
      });

  Future<void> _send(List<SchoolClass> classes) async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      // The missing fields are at the top.
      if (_scroll.hasClients) {
        await _scroll.animateTo(0,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
      return;
    }
    if (_audience == AnnouncementAudience.classes && _classIds.isEmpty) {
      Ui.info(context, AppStrings.pickClassesFirst);
      return;
    }
    if (_audience == AnnouncementAudience.people && _servantIds.isEmpty) {
      Ui.info(context, AppStrings.pickPeopleFirst);
      return;
    }
    final problem = _poll?.problem();
    if (problem != null) {
      Ui.info(context, problem);
      return;
    }
    if (!ConnectivityService.instance.isOnline) {
      Ui.info(context, AppStrings.announcementNeedsConnection);
      return;
    }

    final audience = _audienceText(classes);
    final yes = await Ui.confirm(
      context,
      title: AppStrings.sendAnnouncement,
      message: AppStrings.confirmSendAnnouncement(audience),
      confirmLabel: AppStrings.sendAnnouncement,
    );
    if (!yes || !mounted) return;

    var count = 0;
    final ok = await Ui.runGuarded(context, () async {
      count = await _repository.send(
        title: _title.text,
        body: _body.text,
        audience: _audience,
        classIds: _classIds.toList(),
        servantIds: _servantIds.toList(),
        includeGeneral: _includeGeneral,
        poll: _poll,
      );
    });
    if (!ok || !mounted) return;
    Ui.success(context, AppStrings.announcementSent(count));
    // The guard reads [_dirty] when it rebuilds, so pop after that frame.
    setState(() => _dirty = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(true);
    });
  }

  /// Loads the servants (active, not hidden, not me) and opens the picker.
  Future<void> _pickPeople() async {
    final me = context.read<SessionController>().profile?.id;
    if (_servants == null) {
      final ok = await Ui.runGuarded(context, () async {
        final all =
            await const ServantRepository().servants(includeInactive: false);
        _servants = [
          for (final p in all)
            if (p.id != me) p,
        ];
      });
      if (!ok || !mounted) return;
    }
    final picked = await showServantPicker(
      context,
      servants: _servants!,
      selected: _servantIds,
    );
    if (picked == null || !mounted) return;
    _change(() => _servantIds = picked);
  }

  @override
  Widget build(BuildContext context) {
    return UnsavedChangesGuard(
      dirty: _dirty,
      child: Scaffold(
        appBar: AppBar(title: const Text(AppStrings.newAnnouncement)),
        body: AsyncSection<List<SchoolClass>>(
          load: () => _classesRepo.list(),
          enableRefresh: false,
          builder: (context, classes, reload) => Form(
            key: _formKey,
            onChanged: () {
              if (!_dirty) setState(() => _dirty = true);
            },
            child: Column(
              children: [
                // Not a lazy list: a field scrolled away must still be
                // checked by the form.
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _messageCard(),
                        const SizedBox(height: 12),
                        _audienceCard(classes),
                        const SizedBox(height: 12),
                        PollEditor(
                          onChanged: (poll) => _change(() => _poll = poll),
                        ),
                      ],
                    ),
                  ),
                ),
                _sendBar(classes),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _messageCard() => SectionCard(
        title: AppStrings.announcementMessageSection,
        icon: Icons.edit_note_rounded,
        child: Column(
          children: [
            TextFormField(
              controller: _title,
              maxLength: 120,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: AppStrings.announcementTitleLabel,
              ),
              validator: _required,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _body,
              maxLength: 2000,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(
                labelText: AppStrings.announcementBodyLabel,
                alignLabelWithHint: true,
              ),
              validator: _required,
            ),
          ],
        ),
      );

  static String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? AppStrings.requiredField : null;

  Widget _audienceCard(List<SchoolClass> classes) => SectionCard(
        title: AppStrings.announcementAudience,
        icon: Icons.group_rounded,
        child: AudienceSelector(
          audience: _audience,
          onAudience: (a) {
            if (a != _audience) _change(() => _audience = a);
            // Nobody chosen yet: go straight to the list.
            if (a == AnnouncementAudience.people && _servantIds.isEmpty) {
              _pickPeople();
            }
          },
          includeGeneral: _includeGeneral,
          onIncludeGeneral: (on) => _change(() => _includeGeneral = on),
          classes: [
            for (final c in classes) ClassFilterOption(id: c.id, name: c.name),
          ],
          classIds: _classIds,
          onToggleClass: (id) => _change(() {
            if (!_classIds.remove(id)) _classIds.add(id);
          }),
          people: _chosenPeople,
          onRemovePerson: (id) =>
              _change(() => _servantIds = {..._servantIds}..remove(id)),
          onPickPeople: _pickPeople,
        ),
      );

  Widget _sendBar(List<SchoolClass> classes) => Material(
        color: Colors.white,
        elevation: 8,
        shadowColor: Colors.black26,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _summary(classes),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 6),
                FilledButton.icon(
                  onPressed: () => _send(classes),
                  icon: const Icon(Icons.send_rounded),
                  label: const Text(AppStrings.sendAnnouncement),
                ),
              ],
            ),
          ),
        ),
      );
}
