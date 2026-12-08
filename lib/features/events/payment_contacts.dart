import '../../core/utils/phone.dart';
import '../../core/utils/whatsapp.dart';
import '../../data/models/child.dart';

/// The payments tab's call and WhatsApp numbers, by child id. Read once
/// when the tab first loads; reloads after a payment reuse them. A failed
/// read leaves none (the buttons are extras) and is tried again next time.
class PaymentContacts {
  PaymentContacts(this._read);

  final Future<List<Child>> Function() _read;
  bool _loaded = false;

  /// Who to ring for each child: his own number, else his mother's, else
  /// his father's. Children with no number at all are left out.
  Map<String, String> phones = const {};

  /// The same for WhatsApp, in its international form.
  Map<String, String> whatsapps = const {};

  Future<void> load() async {
    if (_loaded) return;
    try {
      final children = await _read();
      phones = {
        for (final c in children)
          if (callNumberFor(c) case final n?) c.id: n,
      };
      whatsapps = {
        for (final c in children)
          if (WhatsApp.numberFor(c) case final n?) c.id: n,
      };
      _loaded = true;
    } catch (_) {
      phones = const {};
      whatsapps = const {};
    }
  }
}
