/// The most characters a day's reason may hold (a feast's name or typed text);
/// the database refuses more.
const kBreakReasonMaxLength = 40;

/// The feasts offered when an إجازة's reason is «عيد»: the ones the service stops
/// for. The chosen name is what is saved, so a renamed one is asked again on its
/// next save.
const kCopticFeasts = <String>[
  'ليلة عيد القيامة',
  'عيد الميلاد',
  'ليلة عيد الغطاس',
  'سبت لعازر',
];
