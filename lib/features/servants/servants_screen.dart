import 'package:flutter/material.dart';
import '../../core/utils/phone.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/arabic_sort.dart';
import '../../core/utils/whatsapp.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/async_section.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/whatsapp_icon.dart';
import '../../core/utils/avatar_initial.dart';
import '../../data/models/child.dart';
import '../../data/models/profile.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../../state/session_controller.dart';
import 'servant_data_screen.dart';
import 'servant_invite_screen.dart';
import 'servant_permissions_card.dart';
import '../../core/widgets/search_field.dart';

/// Admin-only servant management: registered accounts and pending invites.
class ServantsScreen extends StatefulWidget {
  const ServantsScreen({
    super.key,
    this.repository = const ServantRepository(),
    this.classRepository = const ClassRepository(),
  });

  final ServantRepository repository;
  final ClassRepository classRepository;

  @override
  State<ServantsScreen> createState() => _ServantsScreenState();
}

class _ServantsScreenState extends State<ServantsScreen> {
  ServantRepository get _repository => widget.repository;
  ClassRepository get _classes => widget.classRepository;

  final _sectionKey = GlobalKey<AsyncSectionState<_ServantsData>>();
  final _search = TextEditingController();

  /// The tile tapped above the list; null shows everyone.
  _Group? _group;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Profile> _visible(List<Profile> all) {
    final q = ArabicSort.key(_search.text);
    return all.where((p) {
      if (_group != null && !_group!.matches(p)) return false;
      if (q.isEmpty) return true;
      return ArabicSort.key(p.fullName).contains(q) ||
          (p.email ?? '').toLowerCase().contains(q) ||
          (p.mobile ?? '').contains(q);
    }).toList();
  }

  // Five independent reads, side by side.
  Future<_ServantsData> _load() async {
    final (servants, invites, assignments, details, classes) = await (
      _repository.servants(),
      _repository.pendingInvites(),
      _classes.allAssignments(),
      _repository.details(),
      _classes.list(),
    ).wait;
    return _ServantsData(
      servants: servants,
      invites: invites,
      assignments: assignments,
      details: details,
      classes: classes,
    );
  }

  Future<void> _reload() =>
      _sectionKey.currentState?.reload() ?? Future.value();

  Future<void> _invite() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const ServantInviteScreen()),
    );
    if (created == true) await _reload();
  }

  Future<void> _openData(_ServantsData data, Profile servant) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ServantDataScreen(
          servant: servant,
          details: data.details[servant.id],
          classes: data.classes,
          assignment: data.assignments
              .where((a) => a.servantId == servant.id)
              .firstOrNull,
        ),
      ),
    );
    if (saved == true) await _reload();
  }

  Future<void> _openPermissions(Profile servant) async {
    final saved = await showServantPermissionsSheet(
      context,
      servant: servant,
      repository: _repository,
    );
    if (saved && mounted) await _reload();
  }

  Future<void> _toggleActive(Profile servant) async {
    final activating = !servant.isActive;
    final confirmed = await Ui.confirm(
      context,
      title: activating
          ? AppStrings.activateServant
          : AppStrings.deactivateServant,
      message: servant.fullName,
      destructive: !activating,
    );
    if (!confirmed || !mounted) return;

    final ok = await Ui.runGuarded(
      context,
      () => _repository.setActive(servant.id, activating),
      successMessage: AppStrings.saved,
    );
    if (ok) await _reload();
  }

  Future<void> _deleteServant(Profile servant) async {
    final confirmed = await Ui.confirm(
      context,
      title: '${AppStrings.deleteServant}: ${servant.fullName}',
      message: AppStrings.confirmDeleteServant,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final ok = await Ui.runGuarded(
      context,
      () => _repository.deleteServant(servant.id),
      successMessage: AppStrings.saved,
    );
    if (ok) await _reload();
  }

  Future<void> _deleteInvite(ServantInvite invite) async {
    final confirmed = await Ui.confirm(
      context,
      title: AppStrings.deleteInvite,
      message: invite.email,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final ok = await Ui.runGuarded(
      context,
      () => _repository.deleteInvite(invite.id),
      successMessage: AppStrings.saved,
    );
    if (ok) await _reload();
  }

  List<Widget> _servantCards(_ServantsData data, String? myId) {
    final visible = _visible(data.servants);
    if (visible.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 24),
          child: EmptyState(
            icon: Icons.person_search_outlined,
            title: AppStrings.noData,
          ),
        ),
      ];
    }
    return [
      for (final servant in visible)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _ServantCard(
            servant: servant,
            classNames: data.classesOf(servant.id),
            isMe: servant.id == myId,
            details: data.details[servant.id],
            onOpen: () => _openData(data, servant),
            // Extra rights are for an active خادم (a خادم عام has them all).
            onPermissions: servant.isActive && servant.role == AppRole.servant
                ? () => _openPermissions(servant)
                : null,
            onToggleActive: () => _toggleActive(servant),
            onDelete: () => _deleteServant(servant),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final myId = context.watch<SessionController>().profile?.id;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.servantsTitle)),
      body: SafeArea(
        child: AsyncSection<_ServantsData>(
          loading: const SkeletonList(),
          key: _sectionKey,
          load: _load,
          builder: (context, data, reload) {
            if (data.servants.isEmpty && data.invites.isEmpty) {
              return ListView(
                children: [
                  const SizedBox(height: 40),
                  EmptyState(
                    icon: Icons.volunteer_activism_outlined,
                    title: AppStrings.noServants,
                    body: AppStrings.inviteHint,
                    action: FilledButton.icon(
                      onPressed: _invite,
                      icon: const Icon(Icons.person_add_alt),
                      label: const Text(AppStrings.addServant),
                    ),
                  ),
                ],
              );
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: staggerAll([
                if (data.invites.isNotEmpty) ...[
                  SectionCard(
                    title: AppStrings.pendingInvites,
                    icon: Icons.mail_rounded,
                    accent: AppColors.gold,
                    child: Column(
                      children: data.invites
                          .map(
                            (invite) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              leading: const Icon(
                                Icons.mark_email_unread_outlined,
                                color: AppColors.warning,
                              ),
                              title: Text(
                                invite.fullName,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${invite.email}'
                                '${invite.createdAt == null ? '' : ' • ${AppDateUtils.formatDate(invite.createdAt!)}'}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: IconButton(
                                tooltip: AppStrings.deleteInvite,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.danger,
                                ),
                                onPressed: () => _deleteInvite(invite),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _Counts(
                  servants: data.servants,
                  selected: _group,
                  onSelected: (g) => setState(() => _group = g),
                ),
                const SizedBox(height: 12),
                SearchField(
                  controller: _search,
                  hint: AppStrings.searchServantHint,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                ..._servantCards(data, myId),
              ]),
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _invite,
        icon: const Icon(Icons.person_add_alt),
        label: const Text(AppStrings.addServant),
      ),
    );
  }
}

/// The tiles above the list: how many of each, tappable to show only them.
enum _Group {
  servants,
  general,
  admins,
  inactive;

  bool matches(Profile p) => switch (this) {
        _Group.servants => p.isActive && p.role == AppRole.servant,
        _Group.general => p.isActive && p.role == AppRole.generalServant,
        _Group.admins => p.isActive && p.role == AppRole.admin,
        _Group.inactive => !p.isActive,
      };
}

class _Counts extends StatelessWidget {
  const _Counts({
    required this.servants,
    required this.selected,
    required this.onSelected,
  });

  final List<Profile> servants;
  final _Group? selected;
  final ValueChanged<_Group?> onSelected;

  @override
  Widget build(BuildContext context) {
    int count(_Group g) => servants.where(g.matches).length;
    final tiles = <(_Group?, String, int, Color, IconData)>[
      (
        null,
        AppStrings.allServants,
        servants.length,
        AppColors.navy,
        Icons.groups_rounded
      ),
      (
        _Group.servants,
        AppStrings.servantsShort,
        count(_Group.servants),
        AppColors.olive,
        Icons.volunteer_activism_rounded
      ),
      (
        _Group.general,
        AppStrings.roleGeneralServant,
        count(_Group.general),
        AppColors.sky,
        Icons.diversity_3_rounded
      ),
      (
        _Group.admins,
        AppStrings.adminsShort,
        count(_Group.admins),
        AppColors.maroon,
        Icons.shield_rounded
      ),
      if (count(_Group.inactive) > 0)
        (
          _Group.inactive,
          AppStrings.inactive,
          count(_Group.inactive),
          AppColors.muted,
          Icons.block_rounded
        ),
    ];
    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _CountTile(
              label: tiles[i].$2,
              value: tiles[i].$3,
              color: tiles[i].$4,
              icon: tiles[i].$5,
              selected: selected == tiles[i].$1,
              onTap: () => onSelected(tiles[i].$1),
            ),
          ),
        ],
      ],
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int value;
  final Color color;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label $value',
      excludeSemantics: true,
      child: Material(
        color: selected ? color : color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: [
                Icon(icon, size: 18, color: selected ? Colors.white : color),
                const SizedBox(height: 2),
                TweenAnimationBuilder<int>(
                  tween: IntTween(begin: 0, end: value),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Text(
                    '$v',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : color,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One servant: initial, name and role, their classes as chips, mobile with
/// a call button. Deactivate and delete sit in a menu, so the list is not a
/// column of red icons.
class _ServantCard extends StatelessWidget {
  const _ServantCard({
    required this.servant,
    required this.classNames,
    required this.isMe,
    required this.details,
    required this.onOpen,
    required this.onPermissions,
    required this.onToggleActive,
    required this.onDelete,
  });

  final Profile servant;
  final List<String> classNames;
  final bool isMe;
  final ServantDetails? details;
  final VoidCallback onOpen;
  final VoidCallback? onPermissions;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  Color get _roleColor => switch (servant.role) {
        AppRole.admin => AppColors.maroon,
        AppRole.generalServant => AppColors.sky,
        AppRole.servant => AppColors.olive,
      };

  @override
  Widget build(BuildContext context) {
    final tint =
        servant.gender == Gender.girl ? AppColors.coral : AppColors.navyLight;
    final mobile = (servant.mobile ?? '').trim();
    final extra = [
      if ((details?.occupation ?? '').trim().isNotEmpty) details!.occupation!,
      if ((details?.confessor ?? '').trim().isNotEmpty) details!.confessor!,
    ];

    final canCall = mobile.isNotEmpty;
    final whatsapp = WhatsApp.normalise(mobile);
    final hasFooter =
        onPermissions != null || canCall || whatsapp != null || !isMe;

    return Opacity(
      opacity: servant.isActive ? 1 : 0.65,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Who: initial, the whole name, role and classes.
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 4, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tint.withValues(alpha: 0.12),
                        border: Border.all(
                          color: tint.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        avatarInitial(servant.fullName),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: tint,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              servant.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _Pill(
                                  text: servant.roleLabel,
                                  color: _roleColor,
                                  icon: Icons.badge_outlined,
                                ),
                                for (final c in classNames)
                                  _Pill(
                                    text: c,
                                    color: AppColors.navy,
                                    icon: Icons.groups_2_outlined,
                                  ),
                                if (!servant.isActive)
                                  const StatusBadge(isActive: false),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                ),
              ),
              // How to reach them, one fact a line.
              if (mobile.isNotEmpty || extra.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 0),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.muted.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (mobile.isNotEmpty)
                          _InfoLine(
                            icon: Icons.phone_iphone_rounded,
                            text: mobile,
                            ltr: true,
                          ),
                        if ((details?.occupation ?? '').trim().isNotEmpty)
                          _InfoLine(
                            icon: Icons.work_outline_rounded,
                            text: details!.occupation!.trim(),
                          ),
                        if ((details?.confessor ?? '').trim().isNotEmpty)
                          _InfoLine(
                            icon: Icons.church_outlined,
                            text: details!.confessor!.trim(),
                          ),
                      ],
                    ),
                  ),
                ),
              if (hasFooter)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 12),
                  child: Row(
                    children: [
                      // All the room the call buttons leave, so its label
                      // is never cut.
                      Expanded(
                        child: onPermissions == null
                            ? const SizedBox.shrink()
                            : Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: _PermissionsButton(
                                  key: ValueKey('permissions-${servant.id}'),
                                  count: servant.permissions.length,
                                  onPressed: onPermissions!,
                                ),
                              ),
                      ),
                      if (canCall)
                        _RoundAction(
                          tooltip: AppStrings.call,
                          color: AppColors.success,
                          onPressed: () => callNumber(mobile),
                          child: const Icon(Icons.call_rounded, size: 20),
                        ),
                      // The same ready check-in message as the servants
                      // contact list.
                      if (whatsapp != null) ...[
                        const SizedBox(width: 8),
                        _RoundAction(
                          tooltip: AppStrings.whatsapp,
                          color: const Color(0xFF25D366),
                          onPressed: () => launchUrl(
                            WhatsApp.link(
                              whatsapp,
                              WhatsApp.servantCheckInMessage(
                                name: servant.fullName,
                                senderName: context
                                    .read<SessionController>()
                                    .displayName,
                              ),
                            ),
                            mode: LaunchMode.externalApplication,
                          ),
                          child: const WhatsAppIcon(size: 20),
                        ),
                      ],
                      // Locking yourself out of the app is not a useful
                      // option.
                      if (!isMe) ...[
                        const SizedBox(width: 2),
                        _CardMenu(
                          isActive: servant.isActive,
                          onToggleActive: onToggleActive,
                          onDelete: onDelete,
                        ),
                      ],
                    ],
                  ),
                )
              else
                const SizedBox(height: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// Deactivate and delete, out of the way.
class _CardMenu extends StatelessWidget {
  const _CardMenu({
    required this.isActive,
    required this.onToggleActive,
    required this.onDelete,
  });

  final bool isActive;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: AppStrings.moreActions,
      icon: const Icon(Icons.more_vert, color: AppColors.muted),
      onSelected: (v) => v == 'active' ? onToggleActive() : onDelete(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'active',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              isActive ? Icons.block : Icons.check_circle_outline,
              color: isActive ? AppColors.warning : AppColors.success,
            ),
            title: Text(
              isActive
                  ? AppStrings.deactivateServant
                  : AppStrings.activateServant,
            ),
          ),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_outline, color: AppColors.danger),
            title: Text(
              AppStrings.deleteServant,
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ),
      ],
    );
  }
}

/// One contact fact with a small icon before it.
class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.ltr = false});

  final IconData icon;
  final String text;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: ltr ? TextDirection.ltr : null,
              // The page's own start: a number read left to right would
              // otherwise sit at the far edge, away from its icon.
              textAlign: Directionality.of(context) == TextDirection.rtl
                  ? TextAlign.right
                  : TextAlign.left,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A round, tinted action in the card's footer.
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.tooltip,
    required this.color,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final Color color;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      color: color,
      style: IconButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.12),
        fixedSize: const Size(40, 40),
        minimumSize: const Size(40, 40),
      ),
      icon: child,
    );
  }
}

/// «إضافة صلاحيات», or how many are on: its own tap, apart from editing.
class _PermissionsButton extends StatelessWidget {
  const _PermissionsButton({
    super.key,
    required this.count,
    required this.onPressed,
  });

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final on = count > 0;
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        backgroundColor: on ? AppColors.sky.withValues(alpha: 0.12) : null,
        side: BorderSide(color: AppColors.sky.withValues(alpha: 0.5)),
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      icon: Icon(on ? Icons.verified_user_rounded : Icons.add_moderator_rounded,
          size: 18),
      // Shrinks a little rather than cut on a very narrow card.
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(AppStrings.permissionsButton(count), maxLines: 1),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color, this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = AppColors.readable(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServantsData {
  const _ServantsData({
    required this.servants,
    required this.invites,
    required this.assignments,
    required this.details,
    required this.classes,
  });

  final List<SchoolClass> classes;
  final Map<String, ServantDetails> details;
  final List<Profile> servants;
  final List<ServantInvite> invites;
  final List<ClassServant> assignments;

  List<String> classesOf(String servantId) => assignments
      .where((item) => item.servantId == servantId)
      .map((item) => item.className)
      .toList();
}
