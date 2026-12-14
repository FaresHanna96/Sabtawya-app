// A WhatsApp follow-up sits with calls on the child's "last phone" fields;
// only a home visit goes to the home fields.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/child.dart';

ChildVisitLog _log(String type) => ChildVisitLog.fromMap({
      'id': 'v1',
      'child_id': 'c1',
      'visit_type': type,
      'visit_date': '2026-12-13',
      'created_at': '2026-12-13T10:00:00Z',
    });

void main() {
  test('WhatsApp is its own type but counts as a remote follow-up', () {
    final w = _log('whatsapp');
    expect(w.isWhatsApp, isTrue);
    expect(w.isPhone, isFalse);
    expect(w.isRemote, isTrue);
  });

  test('a call is remote, a home visit is not', () {
    expect(_log('phone').isRemote, isTrue);
    expect(_log('home').isRemote, isFalse);
    expect(ChildVisitLog.isRemoteType(ChildVisitLog.home), isFalse);
  });
}
