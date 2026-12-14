import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';

/// Where a child stands for the upcoming نشاط ترفيهي being booked.
enum EntryBooking {
  /// No place booked yet.
  none,

  /// A place booked, not paid.
  reserved,

  /// Paid already (counts as booked).
  paid,
}

extension EntryBookingLook on EntryBooking {
  /// Booked, paid or not.
  bool get on => this != EntryBooking.none;

  /// Green once paid, blue while only booked.
  Color get color =>
      this == EntryBooking.paid ? AppColors.success : AppColors.sky;

  /// «احجز مكان» / «محجوز» / «دفع»: fits a trip or any other outing.
  String get label => switch (this) {
        EntryBooking.none => AppStrings.bookShort,
        EntryBooking.reserved => AppStrings.bookedShort,
        EntryBooking.paid => AppStrings.bookedPaidShort,
      };
}

/// The round bookmark on a compact line.
class BookMark extends StatelessWidget {
  const BookMark({super.key, required this.state, required this.onTap});

  final EntryBooking state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = state.on;
    final color = state.color;
    final label = state.label;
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
                  color: on ? color.withValues(alpha: 0.16) : null,
                  border: Border.all(
                    color: on
                        ? color.withValues(alpha: 0.6)
                        : AppColors.muted.withValues(alpha: 0.25),
                    width: 1.4,
                  ),
                ),
                child: Icon(
                  on
                      ? Icons.bookmark_added_rounded
                      : Icons.bookmark_add_outlined,
                  size: 17,
                  color: on ? color : AppColors.muted.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "حجز" / "محجوز" / "دفع" under a child's four toggles.
class BookChip extends StatelessWidget {
  const BookChip({super.key, required this.state, required this.onTap});

  final EntryBooking state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = state.on;
    final paid = state == EntryBooking.paid;
    final color = state.color;
    final label = state.label;
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: on ? color.withValues(alpha: 0.12) : null,
            border: Border.all(
              color: on
                  ? color.withValues(alpha: 0.45)
                  : AppColors.muted.withValues(alpha: 0.3),
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                paid
                    ? Icons.check_circle_rounded
                    : (on
                        ? Icons.bookmark_added_rounded
                        : Icons.bookmark_add_outlined),
                size: 15,
                color: on ? color : AppColors.muted,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: on ? color : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
