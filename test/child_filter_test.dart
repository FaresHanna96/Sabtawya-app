import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/badges.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/reports.dart';
import 'package:sabtawya/features/children/child_filters.dart';

Child _child({
  required String name,
  Gender gender = Gender.boy,
  bool isActive = true,
  DateTime? birthDate,
  String? code,
  String? mobile,
}) =>
    Child(
      id: name,
      classId: 'class-1',
      fullName: name,
      gender: gender,
      isActive: isActive,
      birthDate: birthDate,
      code: code,
      mobile: mobile,
    );

void main() {
  final roster = <Child>[
    _child(
      name: 'مينا',
      birthDate: DateTime(2016, 1, 1),
      code: 'C-001',
      mobile: '01000000001',
    ),
    _child(
      name: 'مريم',
      gender: Gender.girl,
      birthDate: DateTime(2012, 1, 1),
    ),
    _child(name: 'كيرلس', isActive: false),
  ];

  group('ChildFilter', () {
    test('hides inactive children by default', () {
      final result = const ChildFilter().apply(roster);

      expect(result.map((child) => child.fullName), ['مريم', 'مينا']);
    });

    test('the inactive chip shows only the inactive children', () {
      const filter = ChildFilter(inactiveOnly: true);

      expect(filter.apply(roster).map((child) => child.fullName), ['كيرلس']);
      expect(filter.poolSize(roster), 1);
      expect(const ChildFilter().poolSize(roster), 2);
      expect(filter.isNarrowing, isTrue);
    });

    test('filters by gender', () {
      final result = const ChildFilter(gender: Gender.girl).apply(roster);

      expect(result.single.fullName, 'مريم');
    });

    test('searches name, code, and mobile', () {
      expect(const ChildFilter(query: 'C-001').apply(roster).single.fullName,
          'مينا');
      expect(const ChildFilter(query: '0000001').apply(roster).single.fullName,
          'مينا');
      expect(const ChildFilter(query: 'مريم').apply(roster).single.fullName,
          'مريم');
    });

    final ages = [
      _child(name: 'مينا', birthDate: DateTime(2016, 1, 1)),
      _child(name: 'مريم', birthDate: DateTime(2012, 1, 1)),
      _child(name: 'كيرلس'),
    ];

    test('sorts by age, oldest last, and children with no birth date last', () {
      final result = const ChildFilter(sort: ChildSort.age).apply(ages);

      expect(result.map((child) => child.fullName), ['مينا', 'مريم', 'كيرلس']);
    });

    test('reversing the sort keeps undated children last', () {
      final result = const ChildFilter(
        sort: ChildSort.age,
        ascending: false,
      ).apply(ages);

      expect(result.map((child) => child.fullName), ['مريم', 'مينا', 'كيرلس']);
    });

    test('isNarrowing only reports an actual narrowing', () {
      expect(const ChildFilter().isNarrowing, isFalse);
      expect(const ChildFilter(sort: ChildSort.age).isNarrowing, isFalse);
      expect(const ChildFilter(query: 'م').isNarrowing, isTrue);
      expect(const ChildFilter(gender: Gender.boy).isNarrowing, isTrue);
    });

    test('copyWith can clear the gender', () {
      const filter = ChildFilter(gender: Gender.boy);

      expect(filter.copyWith(clearGender: true).gender, isNull);
    });
  });

  group('Gender.tryParse', () {
    test('accepts Arabic and English spellings', () {
      expect(Gender.tryParse('ولد'), Gender.boy);
      expect(Gender.tryParse('بنت'), Gender.girl);
      expect(Gender.tryParse('Male'), Gender.boy);
      expect(Gender.tryParse('f'), Gender.girl);
    });

    test('returns null for anything it cannot read', () {
      expect(Gender.tryParse(null), isNull);
      expect(Gender.tryParse(''), isNull);
      expect(Gender.tryParse('؟'), isNull);
    });
  });

  group('Child', () {
    test('ageYears only counts completed years', () {
      final today = DateTime.now();
      final almost = _child(
        name: 'x',
        birthDate: DateTime(today.year - 8, today.month, today.day)
            .add(const Duration(days: 1)),
      );

      expect(almost.ageYears, 7);
    });

    test('photo_path is not part of the writable columns', () {
      // Keeping it out is what stops an edit or an import from dropping a photo.
      final child = _child(name: 'x').copyWith(photoPath: 'id/1.jpg');

      expect(child.photoPath, 'id/1.jpg');
      expect(child.toWriteMap().containsKey('photo_path'), isFalse);
    });

    test('code is issued by the database, never written by the client', () {
      final child = _child(name: 'x', code: 'C001');

      expect(child.code, 'C001');
      expect(child.toWriteMap().containsKey('code'), isFalse);
    });
  });

  group('badge filter', () {
    final kids = [
      _child(name: 'مينا'),
      _child(name: 'مارك'),
      _child(name: 'بيتر')
    ];

    test('keeps only the holders of the picked badge', () {
      const filter = ChildFilter(badge: KidBadge.vespersMonth);
      expect(
        filter.apply(kids, holders: {'مارك'}).map((c) => c.id),
        ['مارك'],
      );
      // Another badge, another holder set: it narrows again.
      const other = ChildFilter(badge: KidBadge.starSchool);
      expect(
        other.apply(kids, holders: {'بيتر', 'مينا'}).map((c) => c.id).toSet(),
        {'بيتر', 'مينا'},
      );
    });

    test('shows everyone while the holders are still loading', () {
      const filter = ChildFilter(badge: KidBadge.starYear);
      expect(filter.apply(kids).length, 3);
    });

    test('clearBadge removes it and isNarrowing follows', () {
      const filter = ChildFilter(badge: KidBadge.starYear);
      expect(filter.isNarrowing, isTrue);
      final cleared = filter.copyWith(clearBadge: true);
      expect(cleared.badge, isNull);
      expect(cleared.isNarrowing, isFalse);
    });
  });

  group('a code query is not read as a phone number', () {
    final kids = [
      _child(name: 'كاراس', code: 'C184', mobile: '01221842043'),
      _child(name: 'جونير', code: 'C086', mobile: '01228221120'),
      _child(name: 'توني', code: 'C122', mobile: '01282869486'),
    ];
    List<String> found(String query) =>
        ChildFilter(query: query).apply(kids).map((c) => c.id).toList();

    test('a code no child has finds nothing', () {
      expect(found('c221'), isEmpty);
      expect(found('C221'), isEmpty);
      expect(found(' c221 '), isEmpty);
    });

    test('a code finds only the child who has it', () {
      expect(found('c122'), ['توني']);
      expect(found('C086'), ['جونير']);
    });

    test('only the whole code matches, not a part of it', () {
      expect(found('c12'), isEmpty);
      expect(found('c1'), isEmpty);
      expect(found('c'), isEmpty);
    });

    test('plain digits find that code as well as phones', () {
      // C122 by its code, and the two phones holding «122».
      expect(found('122').toSet(), {'كاراس', 'جونير', 'توني'});
      // Only a code holds «086».
      expect(found('086'), ['جونير']);
    });

    test('a number still finds phones that contain it', () {
      expect(found('01228221120'), ['جونير']);
      expect(found('+0122 822-1120'), ['جونير']);
      expect(found('221').toSet(), {'كاراس', 'جونير'});
    });

    test('a name with digits in it is not read as a phone number', () {
      expect(found('جونير 221'), isEmpty);
    });
  });

  group('chips and search narrow together', () {
    final kids = [
      _child(name: 'مينا', code: 'C001'),
      _child(name: 'مينا عادل', code: 'C002'),
      _child(name: 'مريم', gender: Gender.girl, code: 'C003'),
    ];

    test('the follow-up chip takes one Saturday missed or more', () {
      ChildStreak streak(String id, int absent) => ChildStreak(
            childId: id,
            childName: id,
            classId: 'class-1',
            className: '',
            absentStreak: absent,
            presentStreak: 0,
          );

      final streaks = [
        streak('مينا', 1),
        streak('مينا عادل', 2),
        streak('مريم', 6),
        streak('بيشوي', 0),
      ];

      expect(
        ChildFilter.absentIdsOf(streaks),
        {'مينا', 'مينا عادل', 'مريم'},
      );
    });

    test('a child who came last Saturday is not in the follow-up chip', () {
      const attended = ChildStreak(
        childId: 'مينا',
        childName: 'مينا',
        classId: 'class-1',
        className: '',
        absentStreak: 0,
        presentStreak: 3,
      );

      expect(
        const ChildFilter(quick: QuickFilter.absent)
            .apply(kids, absentIds: ChildFilter.absentIdsOf([attended])),
        isEmpty,
      );
    });

    test('there is no chip of its own for one missed Saturday', () {
      expect(QuickFilter.values.map((f) => f.label), isNot(contains('غاب 1')));
    });

    test('text, gender and the absent chip all apply', () {
      const filter = ChildFilter(
        query: 'م',
        gender: Gender.boy,
        quick: QuickFilter.absent,
      );

      expect(
        filter.apply(kids, absentIds: {'مينا عادل', 'مريم'}).map((c) => c.id),
        ['مينا عادل'],
      );
    });
  });

  group('quick chips', () {
    final now = DateTime(2026, 11, 25);
    final kids = [
      Child(
        id: 'أ',
        classId: 'class-1',
        fullName: 'أ عادل فهمي',
        gender: Gender.boy,
        isActive: true,
        birthDate: DateTime(2016, 11, 3),
        mobile: '010',
        motherName: 'م',
        fatherName: 'ب',
        confessionFather: 'أبونا',
        school: 'مدرسة',
        address: 'عنوان',
      ),
      _child(name: 'ب', birthDate: DateTime(2016, 5, 3)),
      _child(name: 'ج'),
    ];

    test('birthday this month keeps only that month', () {
      const f = ChildFilter(quick: QuickFilter.birthdayMonth);
      expect(f.apply(kids, now: now).map((c) => c.id), ['أ']);
    });

    test('missing data keeps children with an empty field', () {
      const f = ChildFilter(quick: QuickFilter.missingInfo);
      expect(f.apply(kids).map((c) => c.id).toSet(), {'ب', 'ج'});
    });

    test('absent uses the ids, and waits while they load', () {
      const f = ChildFilter(quick: QuickFilter.absent);
      expect(f.apply(kids, absentIds: {'ج'}).map((c) => c.id), ['ج']);
      expect(f.apply(kids).length, 3);
    });

    test('a chip narrows, and clearQuick removes it', () {
      const f = ChildFilter(quick: QuickFilter.absent);
      expect(f.isNarrowing, isTrue);
      expect(f.copyWith(clearQuick: true).isNarrowing, isFalse);
    });
  });
}
