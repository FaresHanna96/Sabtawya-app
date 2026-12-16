# Birthday gift mark

Approved 2026-12-16.

**Why:** servants need to see which children got their birthday gift, so no child is
missed and nobody gets two.

**Design** («المزيد» ← «أعياد الميلاد», المخدومين tab)
- Each child's row carries a chip under the name: «لسه ما استلمش الهدية» (grey) or
  «استلم الهدية» (coloured). A tap marks; a tap on a marked one asks first, says who
  marked it and when, then removes the mark.
- The top line counts «🎁 5 من 12 استلموا» for the months and classes on screen.
- A past birthday stays faded, its gift chip does not.
- One mark per child per service year (`attendance_years`), so marks start over with
  the new year in the app.
- Marking: the child's class servants, the admin, and (added the same day at the
  user's request) a servant given «أعياد ميلاد كل الفصول», for any class. That switch
  brings «كل الفصول» with it, like the others that reach other classes, and a خادم عام
  holds it as they hold every switch. Anyone else who sees the child only reads the
  mark. The database enforces all of it.
- Works offline like the other child writes.

**Non-goals:** the servants tab, the Excel and PowerPoint files, notifications.

**Approaches:** (1) a row per child and year (chosen: keeps history, says who and when);
(2) a yes/no column on the child (needs a yearly reset and loses history); (3) reset by
calendar year (a late December gift could not be marked in January).

**Builder's call:** a chip under the name, not a fourth icon at the row's end: on a
360-wide phone four icons leave about 70 px for the name.
