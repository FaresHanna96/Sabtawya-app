import 'dart:convert';

import 'package:archive/archive.dart';

/// Reads back a PowerPoint the app made.
class PptxReader {
  PptxReader(List<int> bytes) : _zip = ZipDecoder().decodeBytes(bytes);

  final Archive _zip;

  String _read(String path) =>
      utf8.decode(_zip.findFile(path)!.content as List<int>);

  /// The slides' files, in the order they are shown.
  late final List<String> _order = () {
    final links = {
      for (final m in RegExp(r'Id="([^"]+)"[^>]*Target="(slides/[^"]+)"')
          .allMatches(_read('ppt/_rels/presentation.xml.rels')))
        m[1]!: m[2]!,
    };
    return [
      for (final m in RegExp(r'<p:sldId [^>]*r:id="([^"]+)"')
          .allMatches(_read('ppt/presentation.xml')))
        links[m[1]]!,
    ];
  }();

  /// Slide [n], from 1, as it is written.
  String slide(int n) => _read('ppt/${_order[n - 1]}');

  static List<String> _texts(String xml) =>
      [for (final t in RegExp('<a:t>([^<]*)</a:t>').allMatches(xml)) t[1]!];

  /// Text outside the places for words: PowerPoint then refuses the file.
  List<String> get stray => [
        for (var n = 1; n <= _order.length; n++)
          for (final m in RegExp('>([^<>]+)<').allMatches(slide(n)
              .replaceAll(RegExp('<(a:t|p:attrName)>[^<]*</'), '<')
              .replaceFirst(RegExp(r'^<\?[^>]*>\s*'), '')))
            m[1]!,
      ];

  /// The slides' width and height, in PowerPoint's own units.
  String get size => RegExp('<p:sldSz ([^/]*)/>')
      .firstMatch(_read('ppt/presentation.xml'))![1]!;

  /// The words of every slide.
  List<List<String>> get words =>
      [for (var n = 1; n <= _order.length; n++) _texts(slide(n))];

  /// The last words of each piece that comes in on slide [n], by its time.
  List<String> comesIn(int n) {
    final xml = slide(n);
    final groups = {
      for (final g in RegExp('<p:grpSp>.*?</p:grpSp>').allMatches(xml))
        RegExp('<p:cNvPr id="([0-9]+)"').firstMatch(g[0]!)![1]!: _texts(g[0]!),
    };
    final steps = [
      for (final step in xml.split('presetClass="entr"').skip(1))
        (
          int.parse(RegExp('delay="([0-9]+)"').firstMatch(step)![1]!),
          groups[RegExp('spid="([0-9]+)"').firstMatch(step)![1]]!.last,
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    assert(steps.map((s) => s.$1).toSet().length == steps.length);
    return [for (final s in steps) s.$2];
  }
}
