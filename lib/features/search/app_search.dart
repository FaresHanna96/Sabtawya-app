import 'package:flutter/material.dart';
import '../../core/utils/phone.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/child.dart';
import '../../data/models/profile.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../children/child_profile_screen.dart';
import '../classes/class_detail_screen.dart';
import '../home/more_entries.dart';
import '../home/more_grid.dart';
import 'recent_children.dart';
import 'search_match.dart';

/// The app's one search, opened from the top bar and from المزيد: pages,
/// classes, children (name, mobile, code) and, for an admin, servants. Words
/// match in any order and spelling variants are ignored (أ/ا, ى/ي, ة/ه).
class AppSearchDelegate extends SearchDelegate<void> {
  AppSearchDelegate({
    required this.classes,
    required this.isAdmin,
    this.childScope,
    this.role = MoreRole.servant,
    this.competitions = false,
    this.onOpenPage,
    RecentChildren? recent,
  })  : recent = recent ?? RecentChildren.instance,
        super(searchFieldLabel: AppStrings.searchEverything);

  final List<ClassOverview> classes;
  final bool isAdmin;

  /// The classes whose children are searched; null for every visible one.
  final Set<String>? childScope;

  /// Whose pages are found.
  final MoreRole role;

  /// A خادم given «المسابقة».
  final bool competitions;
  final void Function(BuildContext context, MoreEntry entry)? onOpenPage;

  /// The children opened last, listed while the box is empty.
  final RecentChildren recent;

  // Loaded once per search, then filtered as the user types.
  late final Future<(List<Child>, List<Profile>)> _data = (
    const ChildRepository().all(includeInactive: false).then((all) => [
          for (final c in all)
            if (childScope?.contains(c.classId) ?? true) c,
        ]),
    isAdmin
        ? const ServantRepository().servants(includeInactive: false)
        : Future.value(const <Profile>[]),
  ).wait;

  @override
  ThemeData appBarTheme(BuildContext context) {
    final base = Theme.of(context);
    return base.copyWith(
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
        hintStyle: TextStyle(color: Colors.white70),
      ),
      textTheme: base.textTheme.copyWith(
        titleLarge: const TextStyle(color: Colors.white, fontSize: 16),
      ),
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) => [
        if (query.isNotEmpty)
          IconButton(
            tooltip: AppStrings.clearSearch,
            icon: const Icon(Icons.clear),
            onPressed: () => query = '',
          ),
      ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
        tooltip: AppStrings.close,
        icon: const BackButtonIcon(),
        onPressed: () => close(context, null),
      );

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  String? _className(String id) {
    for (final c in classes) {
      if (c.classId == id) return c.className;
    }
    return null;
  }

  Widget _results(BuildContext context) {
    final text = query.trim();
    if (text.isEmpty) {
      return _Recent(
        recent: recent,
        children: () async => (await _data).$1,
        tile: (c) => _childTile(context, c, const []),
        pages: MoreCatalog.topFor(role, competitions: competitions),
        onOpenPage: (e) => onOpenPage?.call(context, e),
      );
    }
    final words = searchWords(text);
    if (text.length < 2 || words.isEmpty) {
      return const _Hint(text: AppStrings.searchHint);
    }
    // Also the pages المزيد leaves to the home page («افتقاد الغايبين»).
    final pages = MoreCatalog.search(
      MoreCatalog.entriesFor(role, competitions: competitions),
      text,
    );
    final cls = [
      for (final c in classes)
        if (matchesWords(c.className, words) ||
            matchesWords(c.patronName, words))
          c,
    ];

    return FutureBuilder<(List<Child>, List<Profile>)>(
      future: _data,
      builder: (context, snap) {
        final (children, servants) =
            snap.data ?? (const <Child>[], const <Profile>[]);
        final kids = [
          for (final c in children)
            if (matchesWords(c.fullName, words) ||
                c.matchesCode(text) ||
                [c.mobile, c.motherMobile, c.fatherMobile]
                    .any((m) => (m ?? '').contains(text)))
              c,
        ];
        final serv = [
          for (final s in servants)
            if (matchesWords(s.fullName, words) ||
                (s.mobile ?? '').contains(text))
              s,
        ];
        final found = pages.length + cls.length + kids.length + serv.length;
        if (snap.hasData && found == 0) return _Nothing(query: text);

        return ListView(
          // A new search starts from the top, with its lists short again.
          key: ValueKey(text),
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            _Found(
              title: AppStrings.searchPages,
              rows: [for (final e in pages) _pageTile(context, e, words)],
            ),
            _Found(
              title: AppStrings.classesNav,
              rows: [for (final c in cls) _classTile(context, c, words)],
            ),
            _Found(
              title: '${AppStrings.childrenNav} (${kids.length})',
              rows: [for (final c in kids) _childTile(context, c, words)],
            ),
            _Found(
              title: AppStrings.servantsTitle,
              rows: [for (final s in serv) _servantTile(s, words)],
            ),
            // Pages and classes are here already; the people are on the way.
            if (!snap.hasData)
              snap.hasError
                  ? const _Hint(text: AppStrings.somethingWentWrong)
                  : const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
          ],
        );
      },
    );
  }

  Widget _pageTile(BuildContext context, MoreEntry e, List<String> words) =>
      _Tile(
        icon: e.icon,
        color: e.color,
        title: e.title,
        words: words,
        subtitle: MoreCatalog.groupTitle(e.group),
        onTap: () => onOpenPage?.call(context, e),
      );

  Widget _classTile(
    BuildContext context,
    ClassOverview c,
    List<String> words,
  ) =>
      _Tile(
        icon: Icons.class_outlined,
        color: AppColors.navy,
        title: c.className,
        words: words,
        subtitle: c.patronName,
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ClassDetailScreen(classId: c.classId),
          ),
        ),
      );

  Widget _servantTile(Profile s, List<String> words) => _Tile(
        icon: Icons.volunteer_activism_outlined,
        color: AppColors.olive,
        title: s.fullName,
        words: words,
        subtitle: s.roleLabel,
        trailing: (s.mobile ?? '').isEmpty
            ? null
            : IconButton(
                tooltip: AppStrings.call,
                icon: const Icon(Icons.call_rounded),
                color: AppColors.success,
                onPressed: () => callNumber(s.mobile!.trim()),
              ),
      );

  Widget _childTile(BuildContext context, Child c, List<String> words) => _Tile(
        icon: c.gender == Gender.boy ? Icons.boy : Icons.girl,
        color: c.gender == Gender.boy ? AppColors.sky : AppColors.coral,
        title: c.fullName,
        words: words,
        subtitle: [
          _className(c.classId),
          if ((c.code ?? '').isNotEmpty) c.code,
        ].whereType<String>().join(' • '),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ChildProfileScreen(childId: c.id),
          ),
        ),
      );
}

/// One result: what it is, its name with the matched part marked, and where
/// it belongs.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.color,
    required this.title,
    required this.words,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final List<String> words;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text.rich(
        TextSpan(
          children: [
            for (final (piece, hit) in matchedPieces(title, words))
              TextSpan(
                text: piece,
                style: hit
                    ? TextStyle(
                        backgroundColor: AppColors.gold.withValues(alpha: 0.35),
                      )
                    : null,
              ),
          ],
        ),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      subtitle: subtitle == null || subtitle.isEmpty ? null : Text(subtitle),
      trailing: trailing ??
          (onTap == null
              ? null
              : const Icon(AppIcons.forward, color: AppColors.muted)),
      onTap: onTap,
    );
  }
}

/// Results of one kind in a card: the first five, then «عرض الكل».
class _Found extends StatefulWidget {
  const _Found({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  static const _first = 5;

  @override
  State<_Found> createState() => _FoundState();
}

class _FoundState extends State<_Found> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    if (rows.isEmpty) return const SizedBox.shrink();
    final cut = !_all && rows.length > _Found._first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(title: widget.title),
        _Rows(
          rows: [
            ...cut ? rows.take(_Found._first) : rows,
            if (cut)
              TextButton(
                onPressed: () => setState(() => _all = true),
                child: Text(AppStrings.searchShowAll(rows.length)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Rows in one card, with a line between them.
class _Rows extends StatelessWidget {
  const _Rows({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1),
              row,
            ],
          ],
        ),
      );
}

/// What the empty search shows: the children opened last, with a way to clear
/// them, then the pages this role uses most.
class _Recent extends StatefulWidget {
  const _Recent({
    required this.recent,
    required this.children,
    required this.tile,
    required this.pages,
    required this.onOpenPage,
  });

  final RecentChildren recent;
  final Future<List<Child>> Function() children;
  final Widget Function(Child) tile;
  final List<MoreEntry> pages;
  final void Function(MoreEntry) onOpenPage;

  @override
  State<_Recent> createState() => _RecentState();
}

class _RecentState extends State<_Recent> {
  late Future<List<Child>> _listed = _load();

  @override
  void initState() {
    super.initState();
    widget.recent.changes.addListener(_reload);
  }

  @override
  void dispose() {
    widget.recent.changes.removeListener(_reload);
    super.dispose();
  }

  void _reload() => setState(() {
        _listed = _load();
      });

  /// The recent ids as children, newest first. The children are only read
  /// when there is something to show.
  Future<List<Child>> _load() async {
    final ids = await widget.recent.ids();
    if (ids.isEmpty) return const [];
    final byId = {for (final c in await widget.children()) c.id: c};
    return [
      for (final id in ids)
        if (byId[id] case final child?) child,
    ];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Child>>(
        future: _listed,
        builder: (context, snap) {
          final list = snap.data ?? const <Child>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              if (list.isNotEmpty) ...[
                Row(
                  children: [
                    const Expanded(
                      child: _Section(title: AppStrings.recentChildren),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 8),
                      child: TextButton(
                        onPressed: widget.recent.clear,
                        child: const Text(AppStrings.recentChildrenClear),
                      ),
                    ),
                  ],
                ),
                _Rows(rows: [for (final c in list) widget.tile(c)]),
              ],
              const _Section(title: AppStrings.searchQuickPages),
              MoreGrid(
                entries: widget.pages,
                countOf: (_) => 0,
                onOpen: widget.onOpenPage,
              ),
            ],
          );
        },
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.muted,
          ),
        ),
      );
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted),
        ),
      );
}

/// Nothing found: says so, and what can be searched for.
class _Nothing extends StatelessWidget {
  const _Nothing({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 40,
              color: AppColors.muted,
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.searchNothing(query),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              AppStrings.searchNothingHint,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        ),
      );
}
