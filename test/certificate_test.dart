import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/features/year_end/certificate.dart';

const _sample = [
  Certificate(
    childName: 'مينا عاطف عبد المسيح جرجس ميخائيل',
    className: '3 ولاد',
    yearName: '2026 / 2027',
    title: 'نجم السنة',
  ),
  Certificate(
    childName: 'مريم عادل',
    className: '4 بنات',
    yearName: '2026 / 2027',
    title: 'مواظب',
  ),
];

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cairo = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
    await cairo.load();
  });

  test('one PDF page per certificate', () async {
    final bytes = await certificatesPdf(_sample);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(bytes)),
        hasLength(2));

    // `--dart-define=CERT_OUT=<folder>` keeps a sample to look at.
    const out = String.fromEnvironment('CERT_OUT');
    if (out.isNotEmpty) {
      File('$out/certificates.pdf').writeAsBytesSync(bytes);
      final image = await drawCertificate(_sample.first);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/certificate.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}
