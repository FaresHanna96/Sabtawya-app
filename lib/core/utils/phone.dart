import 'package:url_launcher/url_launcher.dart';

import '../../data/models/child.dart';
import '../l10n/app_strings.dart';

/// Opens the phone's dialer on [number] (spaces around it are ignored).
Future<bool> callNumber(String number) =>
    launchUrl(Uri(scheme: 'tel', path: number.trim()));

/// The number to call for [child]: the child's own, else the mother's, else
/// the father's. Null when none of them has one. The same order as
/// `WhatsApp.numberFor`, so a call and a message reach the same person.
String? callNumberFor(Child? child) {
  if (child == null) return null;
  for (final n in [child.mobile, child.motherMobile, child.fatherMobile]) {
    final t = (n ?? '').trim();
    if (t.isNotEmpty) return t;
  }
  return null;
}

final _egyptMobile = RegExp(r'^01[0125]\d{8}$');

/// Checks a mobile number typed into a form: empty is fine (it is optional),
/// and so is the number already stored ([original]), so an old number brought
/// in from Excel never blocks saving the rest. Anything new must be an
/// Egyptian mobile: 11 digits starting 010, 011, 012 or 015.
String? validateEgyptMobile(String? value, {String? original}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  if (original != null && text == original.trim()) return null;
  return _egyptMobile.hasMatch(text) ? null : AppStrings.mobileEgyptInvalid;
}

/// A servant must have a mobile number: a new one cannot be saved without it,
/// and a stored one cannot be removed. A servant saved without one ([original]
/// empty, not [isNew]) can still have the rest changed.
String? validateServantMobile(
  String? value, {
  String? original,
  bool isNew = false,
}) {
  if ((value?.trim() ?? '').isNotEmpty) return null;
  final stored = (original?.trim() ?? '').isNotEmpty;
  return isNew || stored ? AppStrings.servantMobileRequired : null;
}
