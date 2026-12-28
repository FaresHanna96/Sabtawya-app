import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/reports.dart';
import 'package:sabtawya/data/repositories/report_repository.dart';

ActivityLogEntry _entry(
  String entity,
  Map<String, dynamic> details, {
  String action = 'update',
  String? entityId,
  String? actor = 'أبانوب',
}) =>
    ActivityLogEntry.fromMap({
      'id': 1,
      'action': action,
      'entity': entity,
      'entity_id': entityId,
      'actor_name': actor,
      'created_at': '2026-11-16T10:00:00Z',
      'details': details,
    });

/// The whole sentence, as a reader puts it together.
String _line(ActivityLogEntry e) => '${e.who} ${e.what}';

void main() {
  group('attendance entries', () {
    test('name the child and show the marks', () {
      final e = _entry('attendance_records', {
        'child_id': 'k1',
        'child_name': 'مينا عادل',
        'score': 10,
        'sunday_school': true,
        'vespers': false,
        'mass': true,
        'confession': false,
      });
      expect(_line(e), 'أبانوب عدّل حضور مينا عادل');
      expect(e.extra, 'مدارس الأحد، قداس • الدرجة 10');
      expect(e.childId, 'k1');
    });

    test('an absent child is said to be absent', () {
      final e = _entry(
          'attendance_records',
          {
            'child_id': 'k1',
            'child_name': 'مينا',
            'score': 0,
            'sunday_school': false,
            'vespers': false,
            'mass': false,
            'confession': false,
          },
          action: 'insert');
      expect(_line(e), 'أبانوب أضاف حضور مينا');
      expect(e.extra, 'غائب • الدرجة 0');
    });

    test('an entry from before children were named still reads', () {
      final e = _entry('attendance_records', {'session_id': 's', 'score': 15});
      expect(_line(e), 'أبانوب عدّل سجل حضور');
      expect(e.extra, 'الدرجة 15');
      expect(e.childId, isNull);
    });
  });

  group('attendance taken for a class', () {
    ActivityLogEntry taking(Map<String, dynamic> more) => _entry(
          'attendance_records',
          {
            'kind': 'taking',
            'class_name': 'ملائكة',
            'session_date': '2026-12-19',
            'child_ids': ['k1', 'k2', 'k3'],
            ...more,
          },
          action: 'insert',
          entityId: 's1',
        );

    test('is one entry: who, the class, the day and the counts', () {
      final e = taking({'present': 2, 'absent': 1});
      expect(e.isTaking, isTrue);
      expect(_line(e), 'أبانوب سجّل حضور فصل ملائكة');
      expect(e.extra, 'السبت، 19 ديسمبر 2026 • حضر 2، غاب 1');
      expect(e.childId, isNull);
    });

    test('nobody came', () {
      expect(taking({'present': 0, 'absent': 3}).extra,
          'السبت، 19 ديسمبر 2026 • حضر 0، غاب 3');
    });
  });

  group('attendance corrected later', () {
    Map<String, dynamic> correction(Map<String, dynamic> more) => {
          'kind': 'correction',
          'class_name': 'ملائكة',
          'session_date': '2026-12-19',
          ...more,
        };

    test('one child reads as it always did', () {
      final e = _entry(
          'attendance_records',
          correction({
            'child_ids': ['k1'],
            'child_id': 'k1',
            'child_name': 'مينا عادل',
            'score': 5,
            'sunday_school': false,
            'vespers': false,
            'mass': true,
            'confession': false,
          }));
      expect(e.isTaking, isFalse);
      expect(_line(e), 'أبانوب عدّل حضور مينا عادل');
      expect(e.extra, 'قداس • الدرجة 5');
      expect(e.childId, 'k1');
    });

    test('several children share one entry that names them', () {
      final two = _entry('attendance_records',
          correction({'child_names': ['بولا', 'مينا']}));
      expect(_line(two), 'أبانوب عدّل حضور فصل ملائكة');
      expect(two.extra, 'السبت، 19 ديسمبر 2026 • بولا، مينا');

      final many = _entry('attendance_records',
          correction({'child_names': ['بولا', 'كيرلس', 'مارك', 'مينا']}));
      expect(many.extra, 'السبت، 19 ديسمبر 2026 • بولا، كيرلس، مارك وغيرهم');
    });
  });

  test('the search by child also looks inside a class entry', () {
    expect(
      ReportRepository.activityOfChild('k1'),
      'entity_id.eq.k1,details->>child_id.eq.k1,details->child_ids.cs.["k1"]',
    );
  });

  group('other entries', () {
    test('a child entry is about that child, by its row id', () {
      final e = _entry('children', {'name': 'بولا'}, entityId: 'k9');
      expect(_line(e), 'أبانوب عدّل بيانات المخدوم بولا');
      expect(e.childId, 'k9');
      expect(e.extra, isNull);
    });

    test('an assignment names the servant when it was recorded', () {
      final named =
          _entry('class_servants', {'servant_name': 'مريم'}, action: 'insert');
      expect(_line(named), 'أبانوب أضاف تعيين الخادم مريم');
      final old = _entry('class_servants', {}, action: 'delete');
      expect(_line(old), 'أبانوب حذف تعيين خادم');
    });

    test('no actor and an unknown kind still read', () {
      final e = _entry('profiles', {}, actor: null, action: 'insert');
      expect(_line(e), 'مستخدم أضاف حساب خادم');
    });

    test('a sign-up reads as a request for an account', () {
      final e = _entry('profiles', {}, action: 'signup');
      expect(_line(e), 'أبانوب طلب إنشاء حساب');
    });

    test('an edited child says which fields, in Arabic and once each', () {
      final e = _entry('children', {
        'name': 'بولا',
        'changed': ['address', 'latitude', 'longitude', 'updated_at'],
        'changes': {
          'address': {'old': 'أ', 'new': 'ب'},
        },
      });
      expect(e.extra, 'العنوان، الموقع');
    });
  });
}
