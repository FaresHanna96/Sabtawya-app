// Two papers on one date.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a second paper on one date says so', () {
    final failure = AppFailure.from(const PostgrestException(
      message: 'duplicate key value violates unique constraint '
          '"competitions_week_date_key"',
      code: '23505',
    ));
    expect(failure.message, 'فيه مسابقة تانية في نفس اليوم. اختار يوم تاني');
  });
}
