/// [part] as a percentage of [whole] (0 to 100), 0 when there is no [whole].
/// The one way every report, the Excel sheets and the class lists work an
/// attendance rate out, so the same numbers read the same everywhere.
double percentOf(num part, num whole) => whole > 0 ? part / whole * 100 : 0;
