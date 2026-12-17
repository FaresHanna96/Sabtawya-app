import '../../core/utils/arabic_sort.dart';

/// The words of a search, in the form names are compared in (أ/ا, ة/ه, ى/ي).
List<String> searchWords(String query) =>
    ArabicSort.key(query).split(' ').where((w) => w.isNotEmpty).toList();

/// Whether [text] holds every one of [words], in any order: «مينا عادل» finds
/// «مينا سمير عادل».
bool matchesWords(String? text, List<String> words) {
  if (text == null || words.isEmpty) return false;
  final key = ArabicSort.key(text);
  return words.every(key.contains);
}

/// [text] cut into pieces, each with whether the search matched it, for
/// highlighting. Together the pieces are exactly [text].
List<(String, bool)> matchedPieces(String text, List<String> words) {
  // The comparing form can be shorter than the name (no diacritics), so each
  // of its letters remembers where it came from.
  final folded = StringBuffer();
  final from = <int>[];
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    final k = c.trim().isEmpty ? ' ' : ArabicSort.key(c);
    folded.write(k);
    for (var j = 0; j < k.length; j++) {
      from.add(i);
    }
  }
  final key = folded.toString();
  final on = List.filled(text.length, false);
  for (final w in words) {
    final at = key.indexOf(w);
    if (at < 0) continue;
    for (var i = from[at]; i <= from[at + w.length - 1]; i++) {
      on[i] = true;
    }
  }
  final pieces = <(String, bool)>[];
  var start = 0;
  for (var i = 1; i <= text.length; i++) {
    if (i < text.length && on[i] == on[start]) continue;
    pieces.add((text.substring(start, i), on[start]));
    start = i;
  }
  return pieces;
}
