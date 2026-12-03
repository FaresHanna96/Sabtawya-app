import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/theme/app_theme.dart';

/// What one printed certificate says.
class Certificate {
  const Certificate({
    required this.childName,
    required this.className,
    required this.yearName,
    required this.title,
  });

  final String childName;
  final String className;
  final String yearName;

  /// «نجم السنة», «مواظب» …
  final String title;

  bool get isGirl => className.contains('بنات');
}

/// An A4 page at 150 dpi.
const certificateSize = ui.Size(1240, 1754);

/// Draws one certificate with Flutter's own text engine, so Arabic letters
/// join and read right to left as they do in the app.
Future<ui.Image> drawCertificate(Certificate c) async {
  final logo = await _logo();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);

  _background(canvas);
  _border(canvas);

  const centre = 620.0;

  /// One centred line at [top], made smaller until it fits.
  void line(String text, double top, double size, ui.Color color,
      {FontWeight weight = FontWeight.w600,
      double x = centre,
      double maxWidth = 940}) {
    var fontSize = size;
    late TextPainter painter;
    while (true) {
      painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: AppTheme.fontFamily,
            fontSize: fontSize,
            fontWeight: weight,
            fontVariations: [ui.FontVariation('wght', weight.value.toDouble())],
            color: color,
          ),
        ),
        textDirection: ui.TextDirection.rtl,
      )..layout();
      if (painter.width <= maxWidth || fontSize <= 20) break;
      painter.dispose();
      fontSize -= 4;
    }
    painter.paint(canvas, ui.Offset(x - painter.width / 2, top));
    painter.dispose();
  }

  const logoSize = 250.0;
  canvas.drawImageRect(
    logo,
    ui.Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
    const ui.Rect.fromLTWH(centre - logoSize / 2, 150, logoSize, logoSize),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  logo.dispose();

  line('كنيسة السيدة العذراء مريم والبابا أثناسيوس الرسولي — مدينة نصر', 425,
      30, AppColors.muted);
  line('خدمة 3:6 ابتدائي السبت', 475, 36, AppColors.navy,
      weight: FontWeight.w700);

  line('شهادة تقدير', 545, 112, AppColors.maroon, weight: FontWeight.w800);
  _divider(canvas, 770);

  line(c.isGirl ? 'تُمنح للبطلة' : 'تُمنح للبطل', 805, 42, AppColors.muted);
  line(c.childName, 880, 86, AppColors.navy, weight: FontWeight.w800);
  _fadingRule(canvas, 1055, 360);

  _ribbon(canvas, 1150);
  line(c.title, 1102, 56, const ui.Color(0xFFFFF4D6),
      weight: FontWeight.w800, maxWidth: 500);

  line('فصل ${c.className}  •  سنة ${c.yearName}', 1240, 40, AppColors.navy);
  line('«لَا يَسْتَهِنْ أَحَدٌ بِحَدَاثَتِكَ، بَلْ كُنْ قُدْوَةً لِلْمُؤْمِنِينَ»', 1325,
      36, AppColors.goldText, weight: FontWeight.w700);
  line('(١ تيموثاوس ٤: ١٢)', 1385, 28, AppColors.muted);

  line('أمين الخدمة', 1480, 36, AppColors.navy,
      x: 940, weight: FontWeight.w700);
  canvas.drawLine(
    const ui.Offset(820, 1590),
    const ui.Offset(1060, 1590),
    ui.Paint()
      ..strokeWidth = 2
      ..color = AppColors.muted,
  );
  _seal(canvas, const ui.Offset(300, 1500));

  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
        certificateSize.width.toInt(), certificateSize.height.toInt());
  } finally {
    picture.dispose();
  }
}

/// The service's logo, decoded for one certificate.
Future<ui.Image> _logo() async {
  final data = await rootBundle.load('assets/images/logo.png');
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

const _cream = ui.Color(0xFFFFFDF6);

ui.Paint _stroke(ui.Color color, double width) => ui.Paint()
  ..style = ui.PaintingStyle.stroke
  ..strokeWidth = width
  ..color = color;

ui.Paint _fill(ui.Color color) => ui.Paint()..color = color;

void _background(ui.Canvas canvas) {
  canvas.drawRect(
    ui.Offset.zero & certificateSize,
    ui.Paint()
      ..shader = ui.Gradient.radial(
        const ui.Offset(620, 780),
        1100,
        const [ui.Color(0xFFFFFFFF), _cream, ui.Color(0xFFF8EDD0)],
        const [0, 0.55, 1],
      ),
  );
}

/// A navy band between gold rules, with a medallion in each corner.
void _border(ui.Canvas canvas) {
  final page = ui.Offset.zero & certificateSize;
  canvas.drawRect(page.deflate(52), _stroke(AppColors.navy, 28));
  canvas.drawRect(page.deflate(30), _stroke(AppColors.gold, 6));
  canvas.drawRect(page.deflate(76), _stroke(AppColors.gold, 6));
  canvas.drawRect(page.deflate(92), _stroke(AppColors.gold, 1.5));
  // Small gold diamonds along the band.
  final inner = page.deflate(52);
  for (var x = inner.left + 80; x < inner.right - 60; x += 54) {
    _diamond(canvas, ui.Offset(x, inner.top), 6);
    _diamond(canvas, ui.Offset(x, inner.bottom), 6);
  }
  for (var y = inner.top + 80; y < inner.bottom - 60; y += 54) {
    _diamond(canvas, ui.Offset(inner.left, y), 6);
    _diamond(canvas, ui.Offset(inner.right, y), 6);
  }
  for (final corner in [
    inner.topLeft,
    inner.topRight,
    inner.bottomLeft,
    inner.bottomRight,
  ]) {
    _medallion(canvas, corner);
  }
}

void _diamond(ui.Canvas canvas, ui.Offset at, double r,
    [ui.Color color = AppColors.gold]) {
  canvas.drawPath(
    ui.Path()
      ..moveTo(at.dx, at.dy - r)
      ..lineTo(at.dx + r, at.dy)
      ..lineTo(at.dx, at.dy + r)
      ..lineTo(at.dx - r, at.dy)
      ..close(),
    _fill(color),
  );
}

/// A cross with a dot at the end of each arm, in a ringed circle.
void _medallion(ui.Canvas canvas, ui.Offset at) {
  canvas.drawCircle(at, 44, _fill(AppColors.navy));
  canvas.drawCircle(at, 44, _stroke(AppColors.gold, 5));
  final gold = _fill(AppColors.gold);
  canvas.drawRect(ui.Rect.fromCenter(center: at, width: 9, height: 48), gold);
  canvas.drawRect(ui.Rect.fromCenter(center: at, width: 48, height: 9), gold);
  for (final arm in const [
    ui.Offset(0, -26),
    ui.Offset(0, 26),
    ui.Offset(-26, 0),
    ui.Offset(26, 0),
  ]) {
    canvas.drawCircle(at + arm, 7, gold);
  }
  for (final dot in const [
    ui.Offset(-14, -14),
    ui.Offset(14, -14),
    ui.Offset(-14, 14),
    ui.Offset(14, 14),
  ]) {
    canvas.drawCircle(at + dot, 4, gold);
  }
}

/// A rule that fades out on both sides of the page's middle.
void _fadingRule(ui.Canvas canvas, double y, double half) {
  canvas.drawRect(
    ui.Rect.fromLTRB(620 - half, y, 620 + half, y + 3),
    ui.Paint()
      ..shader = ui.Gradient.linear(
        ui.Offset(620 - half, y),
        ui.Offset(620 + half, y),
        [
          AppColors.gold.withValues(alpha: 0),
          AppColors.gold,
          AppColors.gold.withValues(alpha: 0),
        ],
        const [0, 0.5, 1],
      ),
  );
}

void _divider(ui.Canvas canvas, double y) {
  _fadingRule(canvas, y, 300);
  _diamond(canvas, ui.Offset(620, y + 1.5), 14);
  _diamond(canvas, ui.Offset(588, y + 1.5), 8);
  _diamond(canvas, ui.Offset(652, y + 1.5), 8);
}

/// The maroon ribbon the title sits on.
void _ribbon(ui.Canvas canvas, double middle) {
  for (final side in const [-1.0, 1.0]) {
    final tail = ui.Path()
      ..moveTo(620 + side * 280, middle - 38)
      ..lineTo(620 + side * 400, middle - 38)
      ..lineTo(620 + side * 365, middle + 12)
      ..lineTo(620 + side * 400, middle + 62)
      ..lineTo(620 + side * 280, middle + 62)
      ..close();
    canvas.drawPath(tail, _fill(const ui.Color(0xFF64101D)));
  }
  final band = ui.RRect.fromRectAndRadius(
    ui.Rect.fromCenter(
        center: ui.Offset(620, middle), width: 600, height: 108),
    const ui.Radius.circular(8),
  );
  canvas.drawRRect(band, _fill(AppColors.maroon));
  canvas.drawRRect(band.deflate(9), _stroke(AppColors.gold, 2.5));
}

/// A gold rosette with a star, like a stamped seal.
void _seal(ui.Canvas canvas, ui.Offset at) {
  for (final side in const [-1.0, 1.0]) {
    canvas.drawPath(
      ui.Path()
        ..moveTo(at.dx + side * 8, at.dy + 40)
        ..lineTo(at.dx + side * 62, at.dy + 135)
        ..lineTo(at.dx + side * 36, at.dy + 126)
        ..lineTo(at.dx + side * 20, at.dy + 148)
        ..lineTo(at.dx - side * 20, at.dy + 55)
        ..close(),
      _fill(AppColors.maroon),
    );
  }
  for (var i = 0; i < 28; i++) {
    final angle = i * math.pi / 14;
    canvas.drawCircle(
      at + ui.Offset(math.cos(angle), math.sin(angle)) * 72,
      11,
      _fill(AppColors.gold),
    );
  }
  canvas.drawCircle(at, 74, _fill(AppColors.gold));
  canvas.drawCircle(at, 60, _stroke(_cream, 3));
  final star = ui.Path();
  for (var i = 0; i < 10; i++) {
    final angle = -math.pi / 2 + i * math.pi / 5;
    final p = at + ui.Offset(math.cos(angle), math.sin(angle)) *
        (i.isEven ? 42 : 18);
    i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
  }
  canvas.drawPath(star..close(), _fill(_cream));
}

/// All the certificates in one PDF, an A4 page each.
Future<Uint8List> certificatesPdf(List<Certificate> certificates) async {
  final document = pw.Document();
  for (final c in certificates) {
    final image = await drawCertificate(c);
    final width = image.width;
    final height = image.height;
    final pixels =
        await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    final page = pw.RawImage(
        bytes: pixels!.buffer.asUint8List(), width: width, height: height);
    document.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(page, fit: pw.BoxFit.fill),
    ));
  }
  return document.save();
}
