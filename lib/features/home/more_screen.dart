import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_version.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../core/utils/avatar_initial.dart';
import '../../state/session_controller.dart';
import '../profile/my_profile_screen.dart';
import '../search/open_search.dart';
import '../settings/settings_screen.dart';
import 'more_counts.dart';
import 'more_entries.dart';
import 'more_grid.dart';
import 'whats_new_popup.dart';

/// The hub for everything that does not have its own tab: who you are at the
/// top, a search box, the six places your role uses most (with what is
/// waiting in each), then the rest by group.
///
/// Admin-only entries are hidden for a servant, but the policies are what
/// actually stop the writes: hiding the tile is a convenience, not the control.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key, this.showAppBar = false, this.onUpdateFound});

  final bool showAppBar;

  /// A newer build found by «التحقق من التحديثات», for the shell's banner.
  final ValueChanged<AppUpdate>? onUpdateFound;

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  late Future<Map<MoreCount, int>> _counts = _loadCounts();

  int? _version;
  bool _stale = false;

  Future<Map<MoreCount, int>> _loadCounts() {
    final session = context.read<SessionController>();
    return MoreCounts.load(
      yearId: session.currentYear?.id,
      isAdmin: session.isAdmin,
      userId: session.profile?.id,
      classIds: session.homeClassScope,
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final failed = context.watch<SyncService>().failedCount;

    // Reload the counts after a change anywhere, but only while on screen:
    // a hidden tab waits until it is opened again.
    final version = session.dataVersion;
    if (_version != null && version != _version) _stale = true;
    _version = version;
    if (_stale && TickerMode.valuesOf(context).enabled) {
      _stale = false;
      _counts = _loadCounts();
    }

    final profile = session.profile;
    final role = moreRoleOf(session);
    final subtitle = role == MoreRole.servant
        ? session.myClasses.map((c) => c.className).join('، ')
        : session.currentYear?.name;
    final notesBuild = WhatsNewPopup.latestWithNotes();

    final body = FutureBuilder<Map<MoreCount, int>>(
      future: _counts,
      builder: (context, snapshot) => MoreView(
        role: role,
        competitions: session.canManageCompetitions,
        name: profile?.fullName ?? session.displayName,
        roleLabel: profile?.roleLabel ?? '',
        subtitle: subtitle,
        counts: {
          ...?snapshot.data,
          MoreCount.failedSync: failed,
        },
        version: AppStrings.versionLabel(kAppVersion, kAppBuild),
        onOpen: (entry) =>
            openMoreEntry(context, entry, onUpdateFound: widget.onUpdateFound),
        onSearch: () =>
            openAppSearch(context, onUpdateFound: widget.onUpdateFound),
        onProfile: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const MyProfileScreen()),
        ),
        onLogout: () => confirmLogout(context),
        onWhatsNew: notesBuild == null
            ? null
            : () => WhatsNewPopup.show(context, build: notesBuild),
      ),
    );

    return Scaffold(
      appBar:
          widget.showAppBar ? AppBar(title: const Text(AppStrings.more)) : null,
      body: SafeArea(
        // Pulling down counts the badges again (absences, preps, ...).
        child: RefreshIndicator(
          onRefresh: () {
            final next = _loadCounts();
            setState(() => _counts = next);
            return next.then<void>((_) {}, onError: (Object _) {});
          },
          child: body,
        ),
      ),
    );
  }
}

/// The page itself, from plain values, so tests need no session or network.
class MoreView extends StatelessWidget {
  const MoreView({
    super.key,
    required this.role,
    this.competitions = false,
    required this.name,
    required this.roleLabel,
    required this.counts,
    required this.version,
    required this.onOpen,
    required this.onSearch,
    this.subtitle,
    this.onProfile,
    this.onLogout,
    this.onWhatsNew,
  });

  final MoreRole role;

  /// A خادم given «المسابقة».
  final bool competitions;
  final String name;
  final String roleLabel;

  /// The servant's classes, or the year for an admin.
  final String? subtitle;
  final Map<MoreCount, int> counts;
  final String version;
  final void Function(MoreEntry entry) onOpen;

  /// The box opens the app's one search, the same as the top bar's.
  final VoidCallback onSearch;
  final VoidCallback? onProfile;
  final VoidCallback? onLogout;

  /// Null when no build has notes to show.
  final VoidCallback? onWhatsNew;

  int _countOf(MoreEntry e) => e.count == null ? 0 : counts[e.count] ?? 0;

  @override
  Widget build(BuildContext context) {
    final header = _ProfileHeader(
      name: name,
      roleLabel: roleLabel,
      subtitle: subtitle,
      onTap: onProfile,
      onLogout: onLogout,
    );
    return ListView(
      // Pull to refresh the badges, even when the page fits the screen.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        header,
        const SizedBox(height: 12),
        _SearchBox(onTap: onSearch),
        const SizedBox(height: 16),
        ...staggerAll([
          MoreGrid(
            entries: MoreCatalog.topFor(role, competitions: competitions),
            countOf: _countOf,
            onOpen: onOpen,
          ),
          for (final (group, rows)
              in MoreCatalog.groupsFor(role, competitions: competitions)) ...[
            const SizedBox(height: 16),
            _GroupCard(
              group: group,
              rows: rows,
              countOf: _countOf,
              onOpen: onOpen,
            ),
          ],
        ]),
        const SizedBox(height: 24),
        _Footer(version: version, onWhatsNew: onWhatsNew),
      ],
    );
  }
}

/// Looks like a search field; a tap opens the search itself.
class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: AppStrings.searchEverything,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: const InputDecorator(
            isEmpty: true,
            decoration: InputDecoration(
              hintText: AppStrings.searchEverything,
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
      );
}

// --------------------------------------------------------------- header

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.roleLabel,
    this.subtitle,
    this.onTap,
    this.onLogout,
  });

  final String name;
  final String roleLabel;
  final String? subtitle;
  final VoidCallback? onTap;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppGradients.navyHeader,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 4, 14),
            child: Row(
              children: [
                // One big letter (the first name's), on a gold-to-olive disc
                // with a white ring: two spaced letters read as noise in Arabic.
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [AppColors.gold, AppColors.olive],
                    ),
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    avatarInitial(name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 26,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (roleLabel.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            roleLabel,
                            style: const TextStyle(
                              color: AppColors.navyDark,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                      if (sub != null && sub.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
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

// --------------------------------------------------------------- groups

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.rows,
    required this.countOf,
    required this.onOpen,
  });

  final MoreGroup group;
  final List<MoreEntry> rows;
  final int Function(MoreEntry) countOf;
  final void Function(MoreEntry) onOpen;

  @override
  Widget build(BuildContext context) {
    final (icon, accent) = MoreCatalog.groupLook(group);
    return SectionCard(
      title: MoreCatalog.groupTitle(group),
      icon: icon,
      accent: accent,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      child: Column(
        children: [
          for (final e in rows)
            _Row(entry: e, count: countOf(e), onOpen: onOpen),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.count, required this.onOpen});

  final MoreEntry entry;
  final int count;
  final void Function(MoreEntry) onOpen;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: entry.color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(entry.icon, color: entry.color, size: 20),
      ),
      title: Text(
        entry.title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (count > 0)
            _Pill(
              count: count,
              color: entry.color,
              label: entry.count == MoreCount.openFair
                  ? AppStrings.fairOpenPill
                  : null,
            ),
          const Icon(AppIcons.forward, color: AppColors.muted),
        ],
      ),
      onTap: () => onOpen(entry),
    );
  }
}

// --------------------------------------------------------------- badges

/// The count at the end of a row.
class _Pill extends StatelessWidget {
  const _Pill({required this.count, required this.color, this.label});

  final int count;
  final Color color;

  /// Words instead of the number (e.g. «المعرض مفتوح»).
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label ?? (count > 99 ? '99+' : '$count'),
        style: TextStyle(
          color: AppColors.readable(color),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- footer

class _Footer extends StatelessWidget {
  const _Footer({required this.version, this.onWhatsNew});

  final String version;
  final VoidCallback? onWhatsNew;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          version,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        if (onWhatsNew != null)
          TextButton.icon(
            onPressed: onWhatsNew,
            icon: const Icon(Icons.auto_awesome_rounded, size: 16),
            label: const Text(AppStrings.whatsNewTitle),
          ),
      ],
    );
  }
}
