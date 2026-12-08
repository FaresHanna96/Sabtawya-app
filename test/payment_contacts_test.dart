// The payments tab's call and WhatsApp numbers: read once per tab, not on
// every reload after a payment.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/features/events/payment_contacts.dart';

Child _c(String id, {String? mobile}) => Child(
      id: id,
      classId: 'g3',
      fullName: 'مخدوم $id',
      gender: Gender.boy,
      isActive: true,
      motherMobile: mobile,
    );

void main() {
  test('the children are read once, then reused', () async {
    var reads = 0;
    final contacts = PaymentContacts(() async {
      reads++;
      return [_c('a', mobile: '01012345678'), _c('b')];
    });
    await contacts.load();
    await contacts.load();
    await contacts.load();
    expect(reads, 1);
    expect(contacts.phones.keys, ['a']);
    expect(contacts.whatsapps.keys, ['a']);
  });

  test('a failed read leaves no numbers and tries again next time', () async {
    var reads = 0;
    final contacts = PaymentContacts(() async {
      reads++;
      if (reads == 1) throw Exception('offline');
      return [_c('a', mobile: '01012345678')];
    });
    await contacts.load();
    expect(contacts.phones, isEmpty);
    await contacts.load();
    expect(contacts.phones.keys, ['a']);
    await contacts.load();
    expect(reads, 2);
  });
}
