# Settings page: friendlier and easier to use

Approved 2026-12-16 from a mockup.

**Why:** logout sat under «تغيير كلمة المرور» (easy to tap by mistake), the website
showed a caller-name switch that can never turn on, tapping blocked notifications did
nothing, rows looked different from each other, and the admin's absence choices filled
the middle of the page.

**Design**
- Groups: profile, الإشعارات والمكالمات, الدخول والأمان, التطبيق (only when it has a
  row), لأمين الخدمة (admin), then logout alone at the bottom.
- One row style everywhere: icon badge, title, at most one short line, large tap area.
- Notifications: one row with its state. A tap turns them on; when blocked it opens the
  steps for this device. «تشخيص الإشعارات» is inside that sheet.
- Caller name: a label instead of the switch on the website; on the phone the switch,
  with the long explanation in a sheet.
- Absence alerts: one row with the current choice; the choices open in a sheet.
- Attendance year: one view-only row.

**Non-goals:** no setting removed, no database change.

**Approaches:** (1) regroup the one page and move detail into sheets (chosen: everything
stays one tap away); (2) restyle only (keeps the dead ends); (3) a sub-page per group
(more taps for about eight rows).
