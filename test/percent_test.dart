import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/percent.dart';

void main() {
  test('a share of a whole, as a percentage', () {
    expect(percentOf(8, 10), 80);
    expect(percentOf(1, 3), closeTo(33.33, 0.01));
    expect(percentOf(0, 5), 0);
  });

  test('nothing held is 0, never a division by zero', () {
    expect(percentOf(0, 0), 0);
    expect(percentOf(3, 0), 0);
    expect(percentOf(3, 0).isFinite, isTrue);
  });
}
