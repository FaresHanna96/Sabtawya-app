import 'dart:convert';

import 'package:archive/archive.dart';

/// One slide, drawn with plain PowerPoint shapes so it can still be edited.
/// Places and sizes are in inches.
class PptxSlide {
  PptxSlide(this.background);

  /// PowerPoint's «Standard (4:3)».
  static const width = 10.0;
  static const height = 7.5;

  final String background;

  /// How PowerPoint changes to this slide: the newer effect, and what older
  /// versions show instead. A plain fade without one.
  (String newer, String older)? change;

  final _shapes = StringBuffer();
  final _motions = <_Motion>[];
  int _lastId = 1;

  /// The groups among what moves: PowerPoint lists only the single shapes.
  final _groups = <int>{};

  /// Words with nothing behind them, which PowerPoint moves without a back.
  final _bare = <int>{};

  static int _emu(double inches) => (inches * 914400).round();

  static String _fill(String? color, [int opacity = 100]) => color == null
      ? '<a:noFill/>'
      : '<a:solidFill><a:srgbClr val="$color">'
          '${opacity == 100 ? '' : '<a:alpha val="${opacity * 1000}"/>'}'
          '</a:srgbClr></a:solidFill>';

  static String _line(String? color, double points) => color == null
      ? '<a:ln><a:noFill/></a:ln>'
      : '<a:ln w="${(points * 12700).round()}" cap="rnd">${_fill(color)}'
          '<a:round/></a:ln>';

  int _add(
    double x,
    double y,
    double w,
    double h, {
    required String geometry,
    required String paint,
    double turn = 0,
    String kind = '',
    String body = '',
  }) {
    final id = ++_lastId;
    _shapes.write('<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Shape $id"/>'
        '<p:cNvSpPr/><p:nvPr>$kind</p:nvPr></p:nvSpPr><p:spPr>'
        '<a:xfrm${turn == 0 ? '' : ' rot="${(turn * 60000).round()}"'}>'
        '<a:off x="${_emu(x)}" y="${_emu(y)}"/>'
        '<a:ext cx="${_emu(w)}" cy="${_emu(h)}"/></a:xfrm>'
        '$geometry$paint</p:spPr>$body</p:sp>');
    return id;
  }

  /// A ready-made PowerPoint [shape] such as `ellipse` or `star5`.
  void shape(
    String shape,
    double x,
    double y,
    double w,
    double h, {
    String? color,
    String? line,
    double lineWidth = 2,
    double turn = 0,
    Map<String, int> adjust = const {},
  }) {
    final changes = [
      for (final a in adjust.entries)
        '<a:gd name="${a.key}" fmla="val ${a.value}"/>',
    ].join();
    _add(
      x,
      y,
      w,
      h,
      turn: turn,
      geometry: '<a:prstGeom prst="$shape"><a:avLst>$changes</a:avLst>'
          '</a:prstGeom>',
      paint: _fill(color) + _line(line, lineWidth),
    );
  }

  /// A free drawing: [commands] are M, L, C and Z with whole numbers, on a
  /// board of 100 by 100 stretched over the place.
  void path(
    String commands,
    double x,
    double y,
    double w,
    double h, {
    String? color,
    int opacity = 100,
    String? line,
    double lineWidth = 2,
  }) {
    final out = StringBuffer();
    for (final m in RegExp('([MLCZ])([^MLCZ]*)').allMatches(commands)) {
      final n = [for (final v in RegExp(r'\d+').allMatches(m[2]!)) v[0]!];
      final points = [
        for (var i = 0; i + 1 < n.length; i += 2)
          '<a:pt x="${n[i]}" y="${n[i + 1]}"/>',
      ].join();
      out.write(switch (m[1]) {
        'M' => '<a:moveTo>$points</a:moveTo>',
        'L' => '<a:lnTo>$points</a:lnTo>',
        'C' => '<a:cubicBezTo>$points</a:cubicBezTo>',
        _ => '<a:close/>',
      });
    }
    _add(
      x,
      y,
      w,
      h,
      geometry: '<a:custGeom><a:avLst/><a:gdLst/><a:ahLst/><a:cxnLst/>'
          '<a:rect l="0" t="0" r="r" b="b"/><a:pathLst>'
          '<a:path w="100" h="100"${color == null ? ' fill="none"' : ''}>'
          '$out</a:path></a:pathLst></a:custGeom>',
      paint: _fill(color, opacity) + _line(line, lineWidth),
    );
  }

  /// Right-to-left words in the middle of their place. A [title] names the
  /// slide for PowerPoint's outline and screen readers.
  /// Words on their own. Gives their id, to move them.
  int text(
    String words,
    double x,
    double y,
    double w,
    double h, {
    required double size,
    required String color,
    bool title = false,
    bool shadow = false,
  }) {
    final id = _add(
      x,
      y,
      w,
      h,
      kind: title ? '<p:ph type="title"/>' : '',
      geometry: '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>',
      paint: '<a:noFill/>',
      body: _words([(words, size)], color, shadow: shadow),
    );
    _bare.add(id);
    return id;
  }

  static String _words(List<(String words, double size)> lines, String color,
      {bool shadow = false}) {
    final look = '${_fill(color)}'
        '${shadow ? '<a:effectLst><a:outerShdw blurRad="25400" dist="38100" '
            'dir="2700000" algn="tl" rotWithShape="0">$_shade<a:alpha '
            'val="60000"/></a:srgbClr></a:outerShdw></a:effectLst>' : ''}'
        '<a:latin typeface="+mn-lt"/><a:cs typeface="+mn-cs"/>';
    return '<p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" '
        'bIns="0" anchor="ctr"><a:noAutofit/></a:bodyPr><a:lstStyle/>${[
      for (final (words, size) in lines)
        '<a:p><a:pPr algn="ctr" rtl="1"/>'
            '<a:r><a:rPr lang="ar-EG" sz="${(size * 100).round()}" b="1">'
            '$look</a:rPr><a:t>${_escape(words)}</a:t></a:r></a:p>',
    ].join()}</p:txBody>';
  }

  static const _shade = '<a:srgbClr val="2A1650">';

  /// Lines of words, one under another, each in its own size.
  void lines(List<(String words, double size)> lines, double x, double y,
          double w, double h,
          {required String color}) =>
      _add(
        x,
        y,
        w,
        h,
        geometry: '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>',
        paint: '<a:noFill/>',
        body: _words(lines, color),
      );

  /// Words on a pill with a white edge and a soft shadow, as one shape that
  /// can move and name the slide. Gives its id.
  int pill(
    String words,
    double x,
    double y,
    double w,
    double h, {
    required double size,
    required String color,
    required String fill,
    bool shadow = false,
  }) =>
      _add(
        x,
        y,
        w,
        h,
        kind: '<p:ph type="title"/>',
        geometry: '<a:prstGeom prst="roundRect"><a:avLst>'
            '<a:gd name="adj" fmla="val 50000"/></a:avLst></a:prstGeom>',
        paint: '${_fill(fill)}${_line('FFFFFF', 4.5)}'
            '<a:effectLst><a:outerShdw blurRad="63500" dist="38100" '
            'dir="5400000" algn="ctr" rotWithShape="0">$_shade<a:alpha '
            'val="35000"/></a:srgbClr></a:outerShdw></a:effectLst>',
        body: _words([(words, size)], color, shadow: shadow),
      );

  /// One ready-made shape that can move. Gives its id.
  int single(String shape, double x, double y, double w, double h,
      {required String color, Map<String, int> adjust = const {}}) {
    this.shape(shape, x, y, w, h, color: color, adjust: adjust);
    return _lastId;
  }

  /// Keeps what [draw] adds together as one piece, turned [turn] degrees, and
  /// gives its id.
  int piece(double x, double y, double w, double h, void Function() draw,
      {double turn = 0}) {
    final id = ++_lastId;
    _groups.add(id);
    final place = 'x="${_emu(x)}" y="${_emu(y)}"/>';
    final size = 'cx="${_emu(w)}" cy="${_emu(h)}"/>';
    _shapes.write('<p:grpSp><p:nvGrpSpPr><p:cNvPr id="$id" name="Group $id"/>'
        '<p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr>'
        '<a:xfrm${turn == 0 ? '' : ' rot="${(turn * 60000).round()}"'}>'
        '<a:off $place<a:ext $size<a:chOff $place<a:chExt $size</a:xfrm>'
        '</p:grpSpPr>');
    draw();
    _shapes.write('</p:grpSp>');
    return id;
  }

  /// What [draw] adds grows in place as one piece at the next click.
  void comeIn(double x, double y, double w, double h, void Function() draw) =>
      _motions.add(_Motion(
        piece(x, y, w, h, draw),
        preset: 'presetID="53" presetSubtype="16"',
        kind: 'entr',
        start: 0,
        onClick: true,
        steps: _entrance(
          const [
            ('ppt_w', [(0, '0'), (100, '#ppt_w')]),
            ('ppt_h', [(0, '0'), (100, '#ppt_h')]),
          ],
          length: 500,
          fade: 500,
        ),
      ));

  static List<_Step> _entrance(
    List<(String side, List<(int percent, String place)> path)> sides, {
    required int length,
    required int fade,
    bool spin = false,
  }) =>
      [
        (
          '<p:set>',
          'dur="1" fill="hold"',
          'style.visibility',
          '<p:to><p:strVal val="visible"/></p:to></p:set>'
        ),
        for (final (side, path) in sides)
          (
            '<p:anim calcmode="lin" valueType="num">',
            'dur="$length" fill="hold"',
            side,
            '<p:tavLst>${[
              for (final (percent, place) in path)
                '<p:tav tm="${percent * 1000}"><p:val><p:strVal val="$place"/>'
                    '</p:val></p:tav>',
            ].join()}</p:tavLst></p:anim>'
          ),
        if (spin)
          (
            '<p:animRot by="21600000">',
            'dur="${(length * 0.8).round()}" fill="hold"',
            'r',
            '</p:animRot>'
          ),
        (
          '<p:animEffect transition="in" filter="fade">',
          'dur="$fade"',
          null,
          '</p:animEffect>'
        ),
      ];

  /// Shape or piece [id] comes in by itself, [delay] seconds after the slide.
  void enter(int id, PptxEntrance how,
          {required double delay, required double seconds}) =>
      _motions.add(_Motion(
        id,
        preset: 'presetID="${how.preset}" presetSubtype="0"',
        kind: 'entr',
        start: (delay * 1000).round(),
        steps: _entrance(how.sides,
            length: (seconds * 1000).round(),
            fade: 250,
            spin: how == PptxEntrance.spin),
      ));

  void _forever(int id, double delay, double seconds,
          {required int preset,
          required String kind,
          required String open,
          String? names,
          required String close,
          bool back = true}) =>
      _motions.add(_Motion(
        id,
        preset: 'presetID="$preset" presetSubtype="0" '
            'repeatCount="indefinite"'
            '${back ? ' autoRev="1" accel="50000" decel="50000"' : ''}',
        kind: kind,
        start: (delay * 1000).round(),
        steps: [
          (open, 'dur="${(seconds * 1000).round()}" fill="hold"', names, close),
        ],
      ));

  /// Keeps tilting [degrees] and back.
  void rock(int id, double degrees,
          {required double delay, required double seconds}) =>
      _forever(id, delay, seconds,
          preset: 8,
          kind: 'emph',
          open: '<p:animRot by="${(degrees * 60000).round()}">',
          names: 'r',
          close: '</p:animRot>');

  /// Keeps turning all the way round.
  void turnRound(int id, {required double delay, required double seconds}) =>
      _forever(id, delay, seconds,
          preset: 8,
          kind: 'emph',
          open: '<p:animRot by="21600000">',
          names: 'r',
          close: '</p:animRot>',
          back: false);

  /// Keeps growing to [percent] and back.
  void swell(int id, int percent,
          {required double delay, required double seconds}) =>
      _forever(id, delay, seconds,
          preset: 6,
          kind: 'emph',
          open: '<p:animScale>',
          close: '<p:by x="${percent * 1000}" y="${percent * 1000}"/>'
              '</p:animScale>');

  /// Keeps rising a little and coming back.
  void bob(int id, {required double delay, required double seconds}) =>
      _forever(id, delay, seconds,
          preset: 0,
          kind: 'path',
          open: '<p:animMotion origin="layout" path="M 0 0 L 0 -0.025 E" '
              'pathEditMode="relative" ptsTypes="AA">',
          names: 'ppt_x|ppt_y',
          close: '</p:animMotion>');

  /// What [draw] adds keeps travelling [by] so many slide heights, down or
  /// (below zero) up, swaying a little. With [back] it returns the same way;
  /// without, it starts over.
  void drift(
    double x,
    double y,
    double w,
    double h,
    void Function() draw, {
    required double by,
    required double seconds,
    double delay = 0,
    bool back = false,
  }) {
    String at(double part) => (by * part).toStringAsFixed(4);
    final sway = back ? 0 : 0.025;
    _motions.add(_Motion(
      piece(x, y, w, h, draw),
      preset: 'presetID="0" presetSubtype="0" repeatCount="indefinite"'
          '${back ? ' autoRev="1" accel="50000" decel="50000"' : ''}',
      kind: 'path',
      start: (delay * 1000).round(),
      steps: [
        (
          '<p:animMotion origin="layout" pathEditMode="relative" '
              'path="M 0 0 C $sway ${at(0.33)} -$sway ${at(0.66)} 0 ${at(1)} E" '
              'ptsTypes="AA">',
          'dur="${(seconds * 1000).round()}" fill="hold"',
          'ppt_x|ppt_y',
          '</p:animMotion>'
        ),
      ],
    ));
  }

  /// What [draw] adds keeps growing a little and shrinking back.
  void flicker(double x, double y, double w, double h, void Function() draw,
          {required double seconds, double delay = 0}) =>
      _motions.add(_Motion(
        piece(x, y, w, h, draw),
        preset: 'presetID="6" presetSubtype="0" repeatCount="indefinite" '
            'autoRev="1"',
        kind: 'emph',
        start: (delay * 1000).round(),
        steps: [
          (
            '<p:animScale>',
            'dur="${(seconds * 1000).round()}" fill="hold"',
            null,
            '<p:by x="112000" y="130000"/></p:animScale>'
          ),
        ],
      ));

  /// What moves by itself starts with the slide; each piece that waits for a
  /// click has its own.
  String get _timing {
    if (_motions.isEmpty) return '';
    var id = 2;
    final builds = <int, int>{};
    final list = StringBuffer();
    // A single shape's effects are numbered, and listed after the timing.
    String build(int shape) {
      if (_groups.contains(shape)) return '';
      final n = builds[shape] = (builds[shape] ?? -1) + 1;
      list.write('<p:bldP spid="$shape" grpId="$n"'
          '${_bare.contains(shape) ? '' : ' animBg="1"'}/>');
      return ' grpId="$n"';
    }

    String effect(_Motion m, String node) {
      final all = StringBuffer('<p:par><p:cTn id="${++id}" ${m.preset} '
          'presetClass="${m.kind}" fill="hold"${build(m.shape)} '
          'nodeType="$node">'
          '<p:stCondLst><p:cond delay="${m.start}"/></p:stCondLst>'
          '<p:childTnLst>');
      for (final (open, time, names, close) in m.steps) {
        final attributes = names == null
            ? ''
            : '<p:attrNameLst>${[
                for (final n in names.split('|')) '<p:attrName>$n</p:attrName>',
              ].join()}</p:attrNameLst>';
        all.write('$open<p:cBhvr><p:cTn id="${++id}" $time>'
            '<p:stCondLst><p:cond delay="0"/></p:stCondLst></p:cTn>'
            '<p:tgtEl><p:spTgt spid="${m.shape}"/></p:tgtEl>$attributes'
            '</p:cBhvr>$close');
      }
      return '$all</p:childTnLst></p:cTn></p:par>';
    }

    // One step of the slide: waiting for a click unless [begins] says when.
    String step(String begins, String Function() effects) =>
        '<p:par><p:cTn id="${++id}" fill="hold"><p:stCondLst>'
        '<p:cond delay="indefinite"/>$begins</p:stCondLst><p:childTnLst>'
        '<p:par><p:cTn id="${++id}" fill="hold"><p:stCondLst>'
        '<p:cond delay="0"/></p:stCondLst><p:childTnLst>${effects()}'
        '</p:childTnLst></p:cTn></p:par></p:childTnLst></p:cTn></p:par>';

    final moving = _motions.where((m) => !m.onClick);
    final steps = [
      if (moving.isNotEmpty)
        step('<p:cond evt="onBegin" delay="0"><p:tn val="2"/></p:cond>',
            () => [for (final m in moving) effect(m, 'withEffect')].join()),
      for (final m in _motions)
        if (m.onClick) step('', () => effect(m, 'clickEffect')),
    ].join();
    return '<p:timing><p:tnLst><p:par><p:cTn id="1" dur="indefinite" '
        'restart="never" nodeType="tmRoot"><p:childTnLst>'
        '<p:seq concurrent="1" nextAc="seek"><p:cTn id="2" dur="indefinite" '
        'nodeType="mainSeq"><p:childTnLst>$steps</p:childTnLst></p:cTn>'
        '<p:prevCondLst><p:cond evt="onPrev" delay="0"><p:tgtEl><p:sldTgt/>'
        '</p:tgtEl></p:cond></p:prevCondLst><p:nextCondLst>'
        '<p:cond evt="onNext" delay="0"><p:tgtEl><p:sldTgt/></p:tgtEl>'
        '</p:cond></p:nextCondLst></p:seq></p:childTnLst></p:cTn></p:par>'
        '</p:tnLst>${list.isEmpty ? '' : '<p:bldLst>$list</p:bldLst>'}'
        '</p:timing>';
  }

  static String _escape(String words) => const HtmlEscape(
          HtmlEscapeMode(escapeLtGt: true, escapeQuot: true, escapeApos: true))
      .convert(words.replaceAll(RegExp(r'[\x00-\x1F]'), ' '));

  String get _xml => '$_head<p:sld $_names><p:cSld><p:bg><p:bgPr>'
      '${_fill(background)}<a:effectLst/></p:bgPr></p:bg><p:spTree>$_group'
      '$_shapes</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/>'
      '</p:clrMapOvr>$_change$_timing</p:sld>';

  String get _change => switch (change) {
        null => '<p:transition spd="med"><p:fade/></p:transition>',
        (final newer, final older) =>
          '<mc:AlternateContent xmlns:mc="http://schemas.openxmlformats.org/'
              'markup-compatibility/2006"><mc:Choice xmlns:p14="http://schemas.'
              'microsoft.com/office/powerpoint/2010/main" Requires="p14">'
              '<p:transition spd="slow" p14:dur="1400"><p14:$newer/>'
              '</p:transition></mc:Choice><mc:Fallback>'
              '<p:transition spd="slow"><p:$older/></p:transition>'
              '</mc:Fallback></mc:AlternateContent>',
      };
}

/// How a shape or a piece comes in by itself, past its place and back to it.
enum PptxEntrance {
  /// Up from under the slide.
  rise(2, [
    ('ppt_y', [(0, '1+#ppt_h'), (70, '#ppt_y-.05'), (100, '#ppt_y')])
  ]),

  /// Down from above, bouncing.
  drop(2, [
    (
      'ppt_y',
      [
        (0, '0-#ppt_h'),
        (45, '#ppt_y'),
        (62, '#ppt_y-.09'),
        (78, '#ppt_y'),
        (89, '#ppt_y-.03'),
        (100, '#ppt_y')
      ]
    )
  ]),
  fromRight(2, [
    (
      'ppt_x',
      [
        (0, '1+#ppt_w/2'),
        (65, '#ppt_x-.06'),
        (84, '#ppt_x+.02'),
        (100, '#ppt_x')
      ]
    )
  ]),
  fromLeft(2, [
    (
      'ppt_x',
      [
        (0, '0-#ppt_w/2'),
        (65, '#ppt_x+.06'),
        (84, '#ppt_x-.02'),
        (100, '#ppt_x')
      ]
    )
  ]),

  /// Growing in its place.
  pop(53, _growing),

  /// Growing while it turns once.
  spin(49, _growing);

  const PptxEntrance(this.preset, this.sides);

  final int preset;
  final List<(String side, List<(int percent, String place)> path)> sides;
}

const _growing = [
  (
    'ppt_w',
    [(0, '0'), (55, '#ppt_w*1.25'), (78, '#ppt_w*.92'), (100, '#ppt_w')]
  ),
  (
    'ppt_h',
    [(0, '0'), (55, '#ppt_h*1.25'), (78, '#ppt_h*.92'), (100, '#ppt_h')]
  ),
];

/// An opening tag, its time, what it changes and the rest of it.
typedef _Step = (String, String, String?, String);

/// One piece's movement.
class _Motion {
  const _Motion(this.shape,
      {required this.preset,
      required this.kind,
      required this.start,
      required this.steps,
      this.onClick = false});

  final int shape;
  final String preset;
  final String kind;

  /// In milliseconds from the slide's start.
  final int start;
  final List<_Step> steps;

  /// Waits for a click instead of starting with the slide.
  final bool onClick;
}

const _head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
const _office = 'http://schemas.openxmlformats.org/officeDocument/2006';
const _package = 'http://schemas.openxmlformats.org/package/2006';
const _drawing = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const _names = 'xmlns:a="$_drawing" xmlns:r="$_office/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
const _group = '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/>'
    '</p:nvGrpSpPr><p:grpSpPr/>';
const _titleBox = '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/>'
    '<p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr>'
    '<p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm>'
    '<a:off x="838200" y="457200"/><a:ext cx="10515600" cy="1005840"/>'
    '</a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>'
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="ar-EG"/>'
    '</a:p></p:txBody></p:sp>';

/// Packs slides into a PowerPoint file.
class PptxFile {
  const PptxFile._();

  static String _rel(String name) => '$_office/relationships/$name';

  static String _links(List<(String type, String target)> to) {
    final all = [
      for (final (i, (type, target)) in to.indexed)
        '<Relationship Id="rId${i + 1}" Type="$type" Target="$target"/>',
    ].join();
    return '$_head<Relationships xmlns="$_package/relationships">$all'
        '</Relationships>';
  }

  /// [colors] are the theme's twelve, from `dk1` to `folHlink`.
  static List<int> pack(
    List<PptxSlide> slides, {
    required String title,
    required Map<String, String> colors,
    String font = 'Arial',
  }) {
    final zip = Archive();
    void add(String path, String xml) {
      final bytes = utf8.encode(xml);
      zip.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    add('[Content_Types].xml', _contentTypes(slides.length));
    add(
        '_rels/.rels',
        _links([
          (_rel('officeDocument'), 'ppt/presentation.xml'),
          (
            '$_package/relationships/metadata/core-properties',
            'docProps/core.xml'
          ),
        ]));
    add(
        'docProps/core.xml',
        '$_head<cp:coreProperties '
            'xmlns:cp="$_package/metadata/core-properties" '
            'xmlns:dc="http://purl.org/dc/elements/1.1/">'
            '<dc:title>${PptxSlide._escape(title)}</dc:title>'
            '</cp:coreProperties>');
    add(
        'ppt/_rels/presentation.xml.rels',
        _links([
          (_rel('slideMaster'), 'slideMasters/slideMaster1.xml'),
          (_rel('theme'), 'theme/theme1.xml'),
          for (var i = 1; i <= slides.length; i++)
            (_rel('slide'), 'slides/slide$i.xml'),
        ]));
    final order = [
      for (var i = 0; i < slides.length; i++)
        '<p:sldId id="${256 + i}" r:id="rId${i + 3}"/>',
    ].join();
    add(
        'ppt/presentation.xml',
        '$_head<p:presentation $_names rtl="1"><p:sldMasterIdLst>'
            '<p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
            '<p:sldIdLst>$order</p:sldIdLst>'
            '<p:sldSz cx="${PptxSlide._emu(PptxSlide.width)}" '
            'cy="${PptxSlide._emu(PptxSlide.height)}" type="screen4x3"/>'
            '<p:notesSz cx="6858000" cy="9144000"/></p:presentation>');
    final accents =
        [for (var i = 1; i <= 6; i++) 'accent$i="accent$i"'].join(' ');
    add(
        'ppt/slideMasters/slideMaster1.xml',
        '$_head<p:sldMaster $_names><p:cSld><p:bg><p:bgRef idx="1001">'
            '<a:schemeClr val="bg1"/></p:bgRef></p:bg><p:spTree>$_group'
            '$_titleBox</p:spTree></p:cSld>'
            '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" $accents '
            'hlink="hlink" folHlink="folHlink"/>'
            '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/>'
            '</p:sldLayoutIdLst></p:sldMaster>');
    add(
        'ppt/slideMasters/_rels/slideMaster1.xml.rels',
        _links([
          (_rel('slideLayout'), '../slideLayouts/slideLayout1.xml'),
          (_rel('theme'), '../theme/theme1.xml'),
        ]));
    add(
        'ppt/slideLayouts/slideLayout1.xml',
        '$_head<p:sldLayout $_names type="titleOnly" preserve="1">'
            '<p:cSld name="Title"><p:spTree>$_group$_titleBox</p:spTree>'
            '</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
            '</p:sldLayout>');
    add('ppt/slideLayouts/_rels/slideLayout1.xml.rels',
        _links([(_rel('slideMaster'), '../slideMasters/slideMaster1.xml')]));
    add('ppt/theme/theme1.xml', _theme(colors, font));
    for (final (i, s) in slides.indexed) {
      add('ppt/slides/slide${i + 1}.xml', s._xml);
      add('ppt/slides/_rels/slide${i + 1}.xml.rels',
          _links([(_rel('slideLayout'), '../slideLayouts/slideLayout1.xml')]));
    }
    return ZipEncoder().encode(zip)!;
  }

  static String _contentTypes(int slides) {
    const part = 'application/vnd.openxmlformats-officedocument';
    const show = '$part.presentationml';
    const package = 'application/vnd.openxmlformats-package';
    final parts = [
      for (final (path, type) in [
        ('ppt/presentation.xml', '$show.presentation.main+xml'),
        ('ppt/slideMasters/slideMaster1.xml', '$show.slideMaster+xml'),
        ('ppt/slideLayouts/slideLayout1.xml', '$show.slideLayout+xml'),
        ('ppt/theme/theme1.xml', '$part.theme+xml'),
        ('docProps/core.xml', '$package.core-properties+xml'),
        for (var i = 1; i <= slides; i++)
          ('ppt/slides/slide$i.xml', '$show.slide+xml'),
      ])
        '<Override PartName="/$path" ContentType="$type"/>',
    ].join();
    return '$_head<Types xmlns="$_package/content-types">'
        '<Default Extension="rels" ContentType="$package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>$parts'
        '</Types>';
  }

  static String _theme(Map<String, String> colors, String font) {
    const fill = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    const effect = '<a:effectStyle><a:effectLst/></a:effectStyle>';
    final fonts = '<a:latin typeface="$font"/><a:ea typeface=""/>'
        '<a:cs typeface="$font"/>';
    final scheme = [
      for (final c in colors.entries)
        '<a:${c.key}><a:srgbClr val="${c.value}"/></a:${c.key}>',
    ].join();
    return '$_head<a:theme xmlns:a="$_drawing" name="Celebration">'
        '<a:themeElements><a:clrScheme name="Celebration">$scheme'
        '</a:clrScheme><a:fontScheme name="Celebration">'
        '<a:majorFont>$fonts</a:majorFont><a:minorFont>$fonts</a:minorFont>'
        '</a:fontScheme><a:fmtScheme name="Celebration">'
        '<a:fillStyleLst>${fill * 3}</a:fillStyleLst><a:lnStyleLst>'
        '${'<a:ln w="9525">$fill</a:ln>' * 3}</a:lnStyleLst>'
        '<a:effectStyleLst>${effect * 3}</a:effectStyleLst>'
        '<a:bgFillStyleLst>${fill * 3}</a:bgFillStyleLst>'
        '</a:fmtScheme></a:themeElements></a:theme>';
  }
}
