/// The one order of the children rankings («أبطال الطايو», «ترتيب الفصل»
/// and the rank on a child's card): more طايو first, then the higher
/// attendance %. Children equal in both have no order between them.
int compareStanding(int pointsA, double pctA, int pointsB, double pctB) {
  final byPoints = pointsB.compareTo(pointsA);
  return byPoints != 0 ? byPoints : pctB.compareTo(pctA);
}

/// The 1-based place of each of [rows] (already best first): those [tied]
/// share one and the next is skipped (1, 1, 3).
List<int> sharedPlaces<T>(List<T> rows, bool Function(T a, T b) tied) {
  final places = <int>[];
  for (var i = 0; i < rows.length; i++) {
    places.add(i > 0 && tied(rows[i - 1], rows[i]) ? places.last : i + 1);
  }
  return places;
}
