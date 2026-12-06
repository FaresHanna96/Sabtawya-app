import 'package:flutter/widgets.dart';

/// The letter an avatar shows for [name]: its first letter, «؟» when it is
/// empty. One place for the servants' lists, the profile, the champions and
/// the payment sheet, so they cannot drift apart.
String avatarInitial(String name) {
  final t = name.trim();
  return t.isEmpty ? '؟' : t.characters.first;
}
