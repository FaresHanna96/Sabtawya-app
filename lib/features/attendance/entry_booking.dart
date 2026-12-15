import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/event.dart';

/// Where a child stands for the upcoming نشاط ترفيهي being booked.
enum EntryBooking {
  /// No place booked yet.
  none,

  /// A place booked, not paid.
  reserved,

  /// Paid some of the price (counts as booked).
  partPaid,

  /// Paid the whole price.
  paid,
}

extension EntryBookingLook on EntryBooking {
  /// Booked, paid or not.
  bool get on => this != EntryBooking.none;

  /// Blue, paid or not: green on this screen means «came».
  Color get color => AppColors.skyText;

  IconData get icon => switch (this) {
        EntryBooking.none => Icons.bookmark_add_outlined,
        EntryBooking.reserved => Icons.bookmark_added_rounded,
        EntryBooking.partPaid => Icons.timelapse_rounded,
        EntryBooking.paid => Icons.paid_rounded,
      };

  /// «حجز رحلة» (the kind of event) / «حاجز» / «دفع جزء» / «مدفوع».
  ///
  /// No [kind]: several events are coming, so just «حجز».
  String label(EventKind? kind) => switch (this) {
        EntryBooking.none =>
          kind == null ? AppStrings.bookAny : AppStrings.bookKind(kind.label),
        EntryBooking.reserved => AppStrings.bookedShort,
        EntryBooking.partPaid => AppStrings.bookedPartShort,
        EntryBooking.paid => AppStrings.bookedPaidShort,
      };
}

/// The round bookmark on a compact line.
class BookMark extends StatelessWidget {
  const BookMark({
    super.key,
    required this.state,
    required this.kind,
    required this.onTap,
  });

  final EntryBooking state;
  final EventKind? kind;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = state.on;
    final color = state.color;
    final label = state.label(kind);
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? color : null,
                ),
                child: Icon(
                  state.icon,
                  size: on ? 17 : 21,
                  color: on ? Colors.white : color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
