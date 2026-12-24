import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every database function the app or a web page calls must still exist after
/// the last migration. 20261222017 dropped one the stats page was using.
void main() {
  Iterable<File> files(String dir, String ext) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith(ext));

  test('no migration drops a function that is still called', () {
    final call = RegExp(r"\brpc(?:<[^(]*>)?\(\s*'([a-z_0-9]+)'");
    final callers = <String, Set<String>>{};
    for (final f in [...files('lib', '.dart'), ...files('web', '.html')]) {
      for (final m in call.allMatches(f.readAsStringSync())) {
        callers.putIfAbsent(m[1]!, () => {}).add(f.path);
      }
    }
    // Only stats.html calls this one: the web pages are read too.
    expect(callers, contains('admin_update_status'));

    final change = RegExp(
        r'^\s*(create(?:\s+or\s+replace)?|drop)\s+function\s+'
        r'(?:if\s+exists\s+)?(?:public\.)?([a-z_0-9]+)',
        caseSensitive: false,
        multiLine: true);
    final exists = <String, bool>{};
    final migrations = files('supabase/migrations', '.sql').toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in migrations) {
      for (final m in change.allMatches(f.readAsStringSync())) {
        exists[m[2]!.toLowerCase()] = m[1]!.toLowerCase() != 'drop';
      }
    }

    final missing = {
      for (final e in callers.entries)
        if (exists[e.key] != true) e.key: e.value,
    };
    expect(missing, isEmpty, reason: 'called but missing from the database');
  });
}
