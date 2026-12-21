// A stand-in for the server's competition tables and functions, for the
// repository and page tests. Made-up names only.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Row = Map<String, dynamic>;

/// A sign-in good for an hour: a mark records who entered it.
String signedIn() {
  final exp =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000;
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return jsonEncode({
    'access_token':
        '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'exp': exp})}.c2ln',
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'r',
    'user': {
      'id': 'u1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-01-01T00:00:00Z',
    },
  });
}

AttendanceYear testYear(String id,
        {bool current = true, int start = 2026, DateTime? end}) =>
    AttendanceYear(
      id: id,
      name: '$start - ${start + 1}',
      startDate: DateTime(start, 9),
      endDate: end ?? DateTime(start + 1, 8, 31),
      sessionWeekday: 6,
      pointsSundaySchool: 5,
      pointsVespers: 5,
      pointsMass: 5,
      pointsConfession: 5,
      maxPointsPerSession: 20,
      isCurrent: current,
    );

class CompetitionServer {
  CompetitionServer() {
    client = SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient(_answer),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    Db.testClient = client;
  }

  late final SupabaseClient client;

  List<AttendanceYear> years = [testYear('y')];
  List<Row> groups = [];
  List<Row> stages = [];
  List<Row> papers = [];
  List<Row> marks = [];
  List<Row> breaks = [];
  List<Row> children = [];
  List<Row> stageGifts = [];

  /// Whose marks the reader is given; null is everyone's.
  Set<String>? marksOfOnly;

  int version = 1;

  /// Set to refuse the next writes with this (code, message).
  (String, String)? refuse;

  /// Every write: the function or table, and what was sent.
  final writes = <(String, Row)>[];
  int _ids = 0;

  /// Entering marks needs a signed-in user.
  Future<void> signIn() => client.auth.setInitialSession(signedIn());

  Future<void> dispose() async {
    Db.testClient = null;
    await client.dispose();
  }

  void group(
    String id,
    String name, {
    String year = 'y',
    (int, int, int) levels = (85, 50, 1),
  }) =>
      groups.add({
        'id': id,
        'year_id': year,
        'name': name,
        'position': groups.length + 1,
        'first_pct': levels.$1,
        'second_pct': levels.$2,
        'third_pct': levels.$3,
      });

  /// Without [group], in the year's one «مسابقة لوقا», named g-[year].
  void stage(String id, String name,
      {String year = 'y', String? group, bool closed = false}) {
    final groupId = group ?? 'g-$year';
    if (groups.every((g) => g['id'] != groupId)) {
      this.group(groupId, 'مسابقة لوقا', year: year);
    }
    stages.add({
      'id': id,
      'year_id': year,
      'group_id': groupId,
      'name': name,
      'position': stages.length + 1,
      'closed_at': closed ? '2026-12-10T10:00:00Z' : null,
    });
  }

  /// [marked]: child id to mark.
  void mark(String paper, String child, int mark, {String? className}) =>
      marks.add({
        'id': '$paper-$child',
        'competition_id': paper,
        'child_id': child,
        'mark': mark,
        'marked_by': 'u1',
        'marked_at': '2026-12-01T00:00:00Z',
        'class_name': className,
      });

  void paper(
    String id,
    String title,
    String date, {
    String? stage,
    String? year = 'y',
    int max = 10,
    Map<String, int> marked = const {},
    String? className,
  }) {
    papers.add({
      'id': id,
      'title': title,
      'week_date': date,
      'max_mark': max,
      'stage_id': stage,
      'year_id': year,
      'created_by': 'u1',
      'created_at': '2026-09-01T00:00:00Z',
    });
    for (final m in marked.entries) {
      mark(id, m.key, m.value, className: className);
    }
  }

  void child(
    String id,
    String name, {
    String classId = 'c1',
    String className = 'فصل c1',
    int order = 1,
    bool active = true,
    String gender = 'boy',
  }) =>
      children.add({
        'id': id,
        'full_name': name,
        'gender': gender,
        'class_id': classId,
        'is_active': active,
        'classes': {'name': className, 'sort_order': order},
      });

  List<Row> _byDate(Iterable<Row> rows) => [...rows]..sort(
      (a, b) => (a['week_date'] as String).compareTo(b['week_date'] as String));

  Row setup(String year) {
    Row line(Row p) => {
          'id': p['id'],
          'title': p['title'],
          'maxMark': p['max_mark'],
          'weekDate': p['week_date'],
          'marks': marks.where((m) => m['competition_id'] == p['id']).length,
        };
    return {
      'version': 'v$version',
      'groups': [
        for (final g in groups.where((g) => g['year_id'] == year))
          {
            'id': g['id'],
            'name': g['name'],
            'levels': {
              'first': g['first_pct'],
              'second': g['second_pct'],
              'third': g['third_pct'],
            },
            'stages': [
              for (final s in stages.where((s) => s['group_id'] == g['id']))
                {
                  'id': s['id'],
                  'name': s['name'],
                  'papers': [
                    for (final p in _byDate(
                        papers.where((p) => p['stage_id'] == s['id'])))
                      line(p),
                  ],
                },
            ],
          },
      ],
      'unstaged': [
        for (final p in _byDate(
            papers.where((p) => p['year_id'] == year && p['stage_id'] == null)))
          line(p),
      ],
    };
  }

  void _save(String year, Row setup) {
    final sentGroups = (setup['groups'] as List).cast<Row>();
    final sent = [
      for (final g in sentGroups) ...(g['stages'] as List).cast<Row>(),
    ];
    papers.removeWhere((p) =>
        p['year_id'] == year &&
        p['stage_id'] != null &&
        !sent.any((s) => (s['papers'] as List).any((x) => x['id'] == p['id'])));
    stages.removeWhere((s) => s['year_id'] == year);
    groups.removeWhere((g) => g['year_id'] == year);
    final groupOf = <Row, String>{};
    for (final g in sentGroups) {
      final id = g['id'] as String? ?? 'new-${++_ids}';
      final l = g['levels'] as Row;
      group(id, g['name'] as String,
          year: year,
          levels: (l['first'] as int, l['second'] as int, l['third'] as int));
      for (final s in (g['stages'] as List).cast<Row>()) {
        groupOf[s] = id;
      }
    }
    for (final s in sent) {
      final id = s['id'] as String? ?? 'new-${++_ids}';
      stage(id, s['name'] as String, year: year, group: groupOf[s]);
      for (final p in (s['papers'] as List).cast<Row>()) {
        final old = papers.where((x) => x['id'] == p['id']).firstOrNull;
        if (old == null) {
          paper('new-${++_ids}', p['title'] as String, p['weekDate'] as String,
              stage: id, year: year, max: p['maxMark'] as int);
        } else {
          old.addAll({
            'title': p['title'],
            'max_mark': p['maxMark'],
            'week_date': p['weekDate'],
            'stage_id': id,
          });
        }
      }
    }
    version++;
  }

  /// The `column=eq.x`, `neq`, `in` and `or` filters the app uses.
  List<Row> _filtered(List<Row> all, http.Request request) {
    bool passes(Row r, String column, String filter) {
      final value = '${r[column]}';
      if (filter.startsWith('eq.')) return value == filter.substring(3);
      if (filter.startsWith('in.')) {
        return filter
            .substring(4, filter.length - 1)
            .replaceAll('"', '')
            .split(',')
            .contains(value);
      }
      return true;
    }

    const reserved = {'select', 'order', 'offset', 'limit', 'or'};
    final query = request.url.queryParameters;
    return [
      for (final r in all)
        if (query.entries.every(
            (q) => reserved.contains(q.key) || passes(r, q.key, q.value)))
          r,
    ]
        .skip(int.parse(query['offset'] ?? '0'))
        .take(int.parse(query['limit'] ?? '1000'))
        .toList();
  }

  Future<http.Response> _answer(http.Request request) async {
    http.Response answer(Object? body, [int status = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request);
    final name = request.url.pathSegments.last;
    final reads = request.method == 'GET' || name == 'competition_setup';
    if (!reads) {
      writes.add((
        name,
        switch (request.body.isEmpty ? null : jsonDecode(request.body)) {
          final Row row => row,
          final List<dynamic> rows => {'rows': rows},
          _ => {},
        },
      ));
      if (refuse case (final code, final message)) {
        return answer({'code': code, 'message': message}, 400);
      }
    }
    final body = request.body.isEmpty ? const <String, dynamic>{} : null;
    final params = body ??
        (writes.isEmpty || reads
            ? jsonDecode(request.body) as Row
            : writes.last.$2);
    switch (name) {
      case 'competition_setup':
        return answer(setup(params['p_year'] as String));
      case 'save_competition_setup':
        if (params['p_version'] != 'v$version') {
          return answer({
            'code': 'PT409',
            'message': 'حد تاني عدّل المسابقات. افتح الصفحة تاني',
          }, 409);
        }
        final year = params['p_year'] as String;
        _save(year, params['p_setup'] as Row);
        return answer(setup(year));
      case 'import_competition_marks':
        if (params['p_version'] != 'v$version') {
          return answer({
            'code': 'PT409',
            'message': 'حد تاني عدّل المسابقات. افتح الصفحة تاني',
          }, 409);
        }
        final year = params['p_year'] as String;
        final gone = params['p_delete'] as List;
        papers.removeWhere((p) => gone.contains(p['id']));
        marks.removeWhere((m) => gone.contains(m['competition_id']));
        _save(year, params['p_setup'] as Row);
        final group = (setup(year)['groups'] as List)[params['p_group'] as int];
        final stagesNow = (group['stages'] as List).cast<Row>();
        var added = 0;
        final sentMarks = (params['p_marks'] as List).cast<Row>();
        for (final m in sentMarks) {
          final papersOf = stagesNow[m['stage'] as int]['papers'] as List;
          final paper = (papersOf[m['paper'] as int] as Row)['id'];
          added++;
          marks.add({
            'id': '$paper-${m['childId']}',
            'competition_id': paper,
            'child_id': m['childId'],
            'mark': m['mark'],
            'marked_by': 'u1',
            'marked_at': '2026-12-01T00:00:00Z',
            'class_name': null,
          });
        }
        version++;
        return answer({'added': added});
      case 'delete_competition_group':
        if (params['p_version'] != 'v$version') {
          return answer({
            'code': 'PT409',
            'message': 'حد تاني عدّل المسابقات. افتح الصفحة تاني',
          }, 409);
        }
        final gone = {
          for (final s in stages)
            if (s['group_id'] == params['p_group']) s['id'],
        };
        papers.removeWhere((p) => gone.contains(p['stage_id']));
        stages.removeWhere((s) => gone.contains(s['id']));
        groups.removeWhere((g) => g['id'] == params['p_group']);
        version++;
        return answer(null);
      case 'set_competition_stage_closed':
        stages.firstWhere((s) => s['id'] == params['p_stage'])['closed_at'] =
            params['p_closed'] == true ? '2026-12-18T10:00:00Z' : null;
        return answer(null);
      case 'move_competitions':
        for (final m in (params['p_moves'] as List).cast<Row>()) {
          papers.firstWhere((p) => p['id'] == m['id'])['week_date'] = m['to'];
        }
        version++;
        return answer(null);
      case 'competitions' when request.method == 'DELETE':
        for (final p in _filtered(papers, request)) {
          papers.remove(p);
          marks.removeWhere((m) => m['competition_id'] == p['id']);
        }
        return answer(<Object>[]);
      case 'competitions':
        final asked = _byDate(_filtered(papers, request));
        if (!(request.url.queryParameters['select'] ?? '')
            .contains('has_marks')) {
          return answer(asked);
        }
        return answer([
          for (final p in asked)
            {
              ...p,
              'has_marks': marks.any((m) => m['competition_id'] == p['id']),
            },
        ]);
      case 'competition_stages':
        return answer(_filtered(stages, request));
      case 'competition_groups':
        return answer(_filtered(groups, request));
      case 'competition_marks' when request.method == 'POST':
        for (final m in (params['rows'] as List).cast<Row>()) {
          marks
            ..removeWhere((x) =>
                x['competition_id'] == m['competition_id'] &&
                x['child_id'] == m['child_id'])
            ..add({
              ...m,
              'id': '${m['competition_id']}-${m['child_id']}',
              'class_name': null,
            });
        }
        return answer(<Object>[], 201);
      case 'competition_marks':
        return answer([
          for (final m in _filtered(marks, request))
            if (marksOfOnly?.contains(m['child_id']) ?? true) m,
        ]);
      case 'competition_stage_gifts' when request.method == 'POST':
        final row = params;
        if (!stageGifts.any((g) =>
            g['child_id'] == row['child_id'] &&
            g['stage_id'] == row['stage_id'])) {
          stageGifts.add({
            ...row,
            'given_at': '2026-12-05T10:00:00Z',
            'giver': {'full_name': 'بيتر'},
          });
        }
        return answer(<Object>[], 201);
      case 'competition_stage_gifts' when request.method == 'DELETE':
        for (final g in _filtered(stageGifts, request)) {
          stageGifts.remove(g);
        }
        return answer(<Object>[]);
      case 'competition_stage_gifts':
        return answer(_filtered(stageGifts, request));
      case 'children':
        return answer(_filtered(children, request));
      case 'lesson_breaks':
        return answer(breaks);
      case 'attendance_years':
        return answer([
          for (final y in years)
            {
              'id': y.id,
              'name': y.name,
              'start_date': y.startDate.toIso8601String().split('T').first,
              'end_date': y.endDate.toIso8601String().split('T').first,
              'is_current': y.isCurrent,
            },
        ]);
    }
    return answer(<Object>[]);
  }
}
