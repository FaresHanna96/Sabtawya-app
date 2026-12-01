# Attendance header: slim, calm and animated

## Why
The card above the roster stacks seven rows before the first child. Goal: less
crowded, friendly and animated. Success: the first child sits clearly higher on a
phone, and every action there today is still available.

Non-goals: child cards, saving, offline drafts, swipe, permissions, the break
and booking lines, the locked / view-only banners, the pinned bar.
Anti-goals: an action that can no longer be found; motion that slows ticking.

## Approaches
| | What | Trade-off |
|---|---|---|
| **A (chosen)** | Slim header, filter with counts, actions in one floating button | Three actions take one more tap |
| B | Large progress ring as the centrepiece | Friendly, but the header stays tall |
| C | Date, bar and count only | Most room, hardest to discover |

## Design
Header card, four rows:
1. Class picker and Saturday (arrows, date, "since" line) side by side.
   Stacked only below 340 px of card width (builder's call).
2. Progress ring with the percent, «حضر 5 من 79», the status word under it
   (same words, colours and icon as today), and the ⋮ menu. Replaces the bar
   and the status pill.
3. Search, full width.
4. One segmented control: الكل / حضر / ما حضرش, each with its count of the
   whole list (the search does not change the counts).

The `markAll` and compact buttons and the «طفل جديد» line leave the header.

### Actions button
A floating «إجراءات» button opens upwards into labelled items:
- تحضير الجميع (who can edit) — opens the same sheet as today
- طفل جديد (when a child can be added today)
- عرض مختصر / عرض كامل

Only allowed items are listed. A tap outside, Back, or choosing an item closes
it. With unsaved marks, «حفظ الحضور» stays the main button and the actions
button shrinks to an icon above it. Hidden when there is no sheet or no child
and nothing to offer.

## Motion
- Ring fills and the count rolls when marks change.
- Ticking an activity gives it a short pop.
- The filter highlight slides to the chosen segment; the list fades in.
- Actions items rise one after another; the + turns into ×.
- The save celebration stays as it is.

All of it is instant when the phone asks for reduced motion (`reduceMotion`).
No new packages.

## Checks
Update the attendance widget tests for the new places (segments instead of
`ChoiceChip`; `markAll` and `quickAddChild` inside the actions button, same
keys). Add tests for segment counts, which actions appear per permission, and
reduced motion. `flutter test`, `flutter analyze`, then look at it in the web
build against the dev backend. No commit, push or release without asking.

## Revision: the whole tab (same day, option "B: soft cards")
After seeing A on the dev site the user asked for a calmer full tab and chose B.
It replaces the header card, ring and floating buttons above:
- No header card. Class and Saturday boxes, then count and status over a thin
  bar, with a search icon that opens the box. Softer filter.
- A fixed bottom bar: «اختصارات» (a sheet: mark all, new child, view, clear
  all, no-lesson day, recorded count and points; the ⋮ menu is gone) and
  «حفظ الحضور», greyed while there is nothing to save.
- Soft cards: name, score, four round marks with names. No gender badge or
  side stripe; "last changed by" is a tap on the score.

## Revision: slimmer (option "A: three rows")
Class and date boxes 44 px with the date on one line (a second line only for a
Saturday still to come); tighter rows; a thinner filter. Each child card is one
row of slim outlined buttons with icon and name; ✓ and green once given. The
large circles and the «+» are gone. The pinned bar is the date and count over
the thin bar, its search behind an icon.

## Revision: icons stay
The tick circle tried after option "A" was dropped: each button keeps its own
icon and only turns green once given. «حضور الخدام» slots get the same raised
look, navy while waiting, and no longer swap their icon for a tick.

## Revision: ripple fill (option "A")
On the cards a given activity fills with solid green spreading from the middle,
its icon and name turn white and the button bounces. Instant under reduced
motion. The servants' round slots are unchanged.
