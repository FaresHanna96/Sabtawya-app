import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// The icon and colour of a «جاي معانا؟» answer, by its position. One look for
/// the event's card and for an announcement's «تأكيد حضور» question.
(IconData, Color) rsvpLook(int i) => switch (i) {
      0 => (Icons.check_circle_rounded, AppColors.success),
      1 => (Icons.cancel_rounded, AppColors.danger),
      _ => (Icons.help_rounded, AppColors.gold),
    };

/// Whether [options] are exactly the three «جاي معانا؟» answers, in order.
bool isRsvpOptions(List<String> options) =>
    options.join('|') == AppStrings.rsvpChoices.join('|');
