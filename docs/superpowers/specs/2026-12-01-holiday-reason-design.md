# A reason for every إجازة and نشاط ترفيهي

Approved 2026-12-01; extended to نشاط ترفيهي the same day. Migration on dev only; not committed, not released.

## Intent
When أمين الخدمة marks a Saturday as إجازة or نشاط ترفيهي they must say why, and servants
see it.

## Behaviour
- Picking either kind in «فيه درس السبت ده؟» asks the reason, from that kind's list:
  - إجازة: **عيد**, **حاجة تانية**.
  - نشاط ترفيهي: **حفلة**, **رحلة**, **يوم ترفيهي**, **حاجة تانية**.
- **عيد**: one feast must be chosen from the list below.
- **حاجة تانية**: a short typed text (40 characters) is required.
- **رحلة**, **حفلة**, **يوم ترفيهي**: nothing more to ask.
- «حفظ» stays disabled until the reason is complete.
- Neither kind changes its rules about the lesson or attendance.

Feasts, only these four: ليلة عيد القيامة، عيد الميلاد، ليلة عيد الغطاس، سبت لعازر.

## Where servants see it
As «إجازة: عيد الصليب», «نشاط ترفيهي: رحلة» or «<kind>: <text>» in the attendance banners,
the lessons tab and home (a tinted card: the reason large, then the kind and what happens to the lesson; no chip), and the notifications for a new day, a changed day and
Friday 5 PM. The child's attendance log and the dashboard chart are unchanged.

## Data
`lesson_breaks` gets `reason` (`feast`, `trip`, `party`, `fun_day`, `other`, or empty) and `reason_detail`
(the feast name or typed text). Both are optional in the database so older app versions
keep saving and reading; only the new app requires them. The database drops a reason the
kind of day does not offer, a half reason (a feast or «other» with no detail), and a
detail on any other reason. So when an older app changes the kind of day, a typed reason
stays and the rest are emptied.

Existing breaks, and ones saved by older apps, show the plain kind. Saving such a day again
in the new app requires a reason.

## Approaches
1. Two columns, list of feasts in the app (**picked**): servers can build the wording, old
   apps ignore the columns.
2. One free text column: simpler, loses which type was chosen.
3. A feasts table: only worth it if the list had to be edited without a release.

## Constraints
Dev database only (`atusdmohomycgqmhoovh`), pushed from an isolated copy after approval.
Migration numbered after `20261205004`.
