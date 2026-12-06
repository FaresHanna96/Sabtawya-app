import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/avatar_initial.dart';

void main() {
  test('the avatar letter is the name\'s first letter', () {
    expect(avatarInitial('أمين خدمة تجريبي'), 'أ');
    expect(avatarInitial('  مينا فايز'), 'م');
    expect(avatarInitial('  ناهد'), 'ن');
    expect(avatarInitial(''), '؟');
    expect(avatarInitial('   '), '؟');
  });
}
