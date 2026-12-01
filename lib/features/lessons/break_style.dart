import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/lesson.dart';

/// The colour and icons of a no-lesson Saturday, shared by the sheet that sets
/// it and the cards that show it.
Color breakColor(LessonBreakKind kind) =>
    kind == LessonBreakKind.holiday ? AppColors.sky : AppColors.gold;

IconData breakReasonIcon(LessonBreakReason reason) => switch (reason) {
      LessonBreakReason.feast => Icons.church_rounded,
      LessonBreakReason.trip => Icons.directions_bus_rounded,
      LessonBreakReason.party => Icons.cake_rounded,
      LessonBreakReason.funDay => Icons.sports_soccer_rounded,
      LessonBreakReason.other => Icons.edit_rounded,
    };

/// One per name in `kCopticFeasts`; a new one gets the church until listed.
IconData feastIcon(String? feast) => switch (feast) {
      'ليلة عيد القيامة' => Icons.wb_twilight_rounded,
      'عيد الميلاد' => Icons.star_rounded,
      'ليلة عيد الغطاس' => Icons.water_drop_rounded,
      'سبت لعازر' => Icons.eco_rounded,
      _ => Icons.church_rounded,
    };

/// The icon of a saved day: its feast's or its reason's, else its kind's.
IconData breakIcon(LessonBreak info) => switch (info.reason) {
      LessonBreakReason.feast => feastIcon(info.reasonDetail),
      // Typed words: the pencil belongs to the form, not to the day.
      LessonBreakReason.other || null => info.kind == LessonBreakKind.holiday
          ? Icons.beach_access_rounded
          : Icons.celebration_rounded,
      final reason => breakReasonIcon(reason),
    };
