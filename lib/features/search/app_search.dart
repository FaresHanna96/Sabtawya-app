import 'package:flutter/material.dart';
import '../../core/utils/phone.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/arabic_sort.dart';
import '../../data/models/child.dart';
import '../../data/models/profile.dart';
import '../../data/models/school_class.dart';
import '../../data/repositories/child_repository.dart';
import '../../data/repositories/servant_repository.dart';
import '../children/child_profile_screen.dart';
import '../classes/class_detail_screen.dart';
import 'recent_children.dart';

/// Search from the top bar: children (name, mobile, code), classes and, for
/// an admin, servants. Spelling variants are ignored (أ/ا, ى/ي, ة/ه).
class AppSearchDelegate extends SearchDelegate<void> {
  AppSearchDelegate({
    required this.classes,
    required this.isAdmin,
    this.childScope,
    RecentChildren? recent,
  })  : recent = recent ?? RecentChildren.instance,
        super(searchFieldLabel: AppStrings.searchEverything);

  final List<ClassOverview> classes;
  final bool isAdmin;

  /// The classes whose children are searched; null for every visible one.
  final Set<String>? childScope;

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
    final q = ArabicSort.key(query);
    if (query.trim().isEmpty) {
      return _Recent(
        recent: recent,
        children: () async => (await _data).$1,
        tile: (c) => _childTile(context, c),
      );
    }
    if (q.length < 2) {
      return const _Hint(text: AppStrings.searchHint);
    }
    bool hit(String? s) => s != null && ArabicSort.key(s).contains(q);

    return FutureBuilder<(List<Child>, List<Profile>)>(
      future: _data,
      builder: (context, snap) {
        if (!snap.hasData) {
          return snap.hasError
              ? const _Hint(text: AppStrings.somethingWentWrong)
              : const Center(child: CircularProgressIndicator());
        }
        final (children, servants) = snap.data!;
        final kids = children
            .where((c) =>
                hit(c.fullName) ||
                c.matchesCode(query) ||
                [c.mobile, c.motherMobile, c.fatherMobile]
                    .any((m) => (m ?? '').contains(q)))
            .take(30)
            .toList();
        final cls = classes
            .where((c) => hit(c.className) || hit(c.patronName))
            .toList();
        final serv = servants
            .where((s) => hit(s.fullName) || (s.mobile ?? '').contains(q))
            .take(15)
            .toList();

        if (kids.isEmpty && cls.isEmpty && serv.isEmpty) {
          return const _Hint(text: AppStrings.noResults);
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (cls.isNotEmpty) ...[
              const _Section(title: AppStrings.classesNav),
              for (final c in cls)
                ListTile(
                  leading:
                      const Icon(Icons.class_outlined, color: AppColors.navy),
                  title: Text(c.className),
                  subtitle: c.patronName == null ? null : Text(c.patronName!),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => ClassDetailScreen(classId: c.classId),
                    ),
                  ),
                ),
            ],
            if (kids.isNotEmpty) ...[
              _Section(title: '${AppStrings.childrenNav} (${kids.length})'),
              for (final c in kids) _childTile(context, c),
            ],
            if (serv.isNotEmpty) ...[
              const _Section(title: AppStrings.servantsTitle),
              for (final s in serv)
                ListTile(
                  leading: const Icon(Icons.volunteer_activism_outlined,
                      color: AppColors.olive),
                  title: Text(s.fullName),
                  subtitle: Text(s.roleLabel),
                  trailing: (s.mobile ?? '').isEmpty
                      ? null
                      : IconButton(
                          tooltip: AppStrings.call,
                          icon: const Icon(Icons.call_rounded),
                          color: AppColors.success,
                          onPressed: () => callNumber(s.mobile!.trim()),
                        ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _childTile(BuildContext context, Child c) => ListTile(
        leading: Icon(
          c.gender == Gender.boy ? Icons.boy : Icons.girl,
          color: c.gender == Gender.boy ? AppColors.sky : AppColors.coral,
        ),
        title: Text(c.fullName),
        subtitle: Text(
          [
            _className(c.classId),
            if ((c.code ?? '').isNotEmpty) c.code,
          ].whereType<String>().join(' • '),
        ),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ChildProfileScreen(childId: c.id),
          ),
        ),
      );
}

/// What the empty search shows: the children opened last, with a way to clear
/// them. With none (or none this person can still see) it is the usual hint.
class _Recent extends StatefulWidget {
  const _Recent({
    required this.recent,
    required this.children,
    required this.tile,
  });

  final RecentChildren recent;
  final Future<List<Child>> Function() children;
  final Widget Function(Child) tile;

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
          if (list.isEmpty) return const _Hint(text: AppStrings.searchHint);
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: _Section(title: AppStrings.recentChildren),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8, top: 8),
                    child: TextButton(
                      onPressed: widget.recent.clear,
                      child: const Text(AppStrings.recentChildrenClear),
                    ),
                  ),
                ],
              ),
              for (final c in list) widget.tile(c),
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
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
