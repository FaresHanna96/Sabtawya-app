import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/announcement.dart';
import 'package:sabtawya/data/repositories/announcement_repository.dart';

void main() {
  const byGender = [AnnouncementAudience.boys, AnnouncementAudience.girls];

  test('the two audiences and their words', () {
    expect(AnnouncementAudience.parse('boys'), AnnouncementAudience.boys);
    expect(AnnouncementAudience.parse('girls'), AnnouncementAudience.girls);
    expect(AnnouncementAudience.boys.label, 'خدام الولاد');
    expect(AnnouncementAudience.girls.label, 'خدام البنات');
    expect(AnnouncementAudience.values.where((a) => a.isByGender), byGender);
  });

  group('what is sent', () {
    Map<String, Object> params(AnnouncementAudience a, {required bool general}) =>
        AnnouncementRepository.sendParams(
            title: 'ع', body: 'ن', audience: a, includeGeneral: general);

    test('the general servants switch goes with boys and girls only', () {
      for (final a in byGender) {
        expect(params(a, general: true)['p_include_general'], isTrue);
        expect(params(a, general: true)['p_audience'], a.value);
        expect(params(a, general: true)['p_class_ids'], isEmpty);
      }
      for (final a in AnnouncementAudience.values) {
        if (a.isByGender) continue;
        expect(params(a, general: true).containsKey('p_include_general'),
            isFalse,
            reason: a.value);
      }
    });

    test('switched off, nothing extra is sent', () {
      for (final a in AnnouncementAudience.values) {
        expect(params(a, general: false).containsKey('p_include_general'),
            isFalse,
            reason: a.value);
      }
    });
  });

  group('the list says who it went to', () {
    Announcement sent(String audience, {Object? general}) =>
        Announcement.fromMap({
          'id': 'a',
          'title': 'ع',
          'body': 'ن',
          'audience': audience,
          'created_at': '2026-11-29T10:00:00Z',
          'recipients': 3,
          'read_count': 1,
          if (general != null) 'include_general': general,
        });

    test('with and without the general servants', () {
      expect(sent('girls', general: false).audienceLabel,
          AppStrings.audienceGirls);
      expect(sent('boys', general: true).audienceLabel,
          AppStrings.withGeneral(AppStrings.audienceBoys));
    });

    test('a database without the column reads as off', () {
      expect(sent('boys').includeGeneral, isFalse);
      expect(sent('all').audienceLabel, AppStrings.audienceAll);
    });
  });
}
