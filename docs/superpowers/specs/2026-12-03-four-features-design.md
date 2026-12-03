# Four new features: brainstorm, design and plan

Date: 2026-12-03 · Status: **design only, nothing built**. Don't implement until asked.

Mockups (Figma, one board per feature, new parts marked with an orange dashed
border): https://www.figma.com/design/HSolQU32nBrlu37qjbvqjg

The four features picked from the feature list:

1. My children per servant (افتقاد موزع على الخدام)
2. Polls and RSVPs on announcements (استطلاع / تأكيد حضور)
3. Saturday duty roster (جدول مهام السبت)
4. Year-end wizard (قفل السنة)

Each one stands on its own: none needs another to be built first. They are
designed, built and released one at a time, in the order above (see "Order and
releases" at the end).

> Where this file says **Assumed**, the reason or the rule was not given by you
> and is my proposal. Every **Open question** is a decision only you can make;
> each has my recommended answer, so the plan can go ahead if you accept it.

---

## What the app has today (relevant parts)

| Area | Today |
|---|---|
| Classes and servants | `class_servants` links servants to classes. A class can have several servants; a servant has one class; a general servant (خادم عام) has none. |
| Follow-up | `AbsenceFollowUpScreen` lists children absent 2, 3 or 4+ Saturdays in a row, per class. «تم الافتقاد» writes a row to `child_visit_logs` (phone or home, date, notes, `recorded_by`). A Sunday cron (`sunday-absence-followup`) pushes a reminder. |
| Announcements | `send_announcement()` (admin only) with audiences all, servants, general, boys, girls, classes, people. Each one creates a row in `notifications` (bell plus push). `announcement_reads()` shows who read it. |
| Servant Saturday | `servant_attendances` (sunday_school / servant_meeting), `servant_substitutes` («مين غطّى؟»), lesson preps. There's no list of Saturday jobs. |
| Year | `attendance_years` holds the dates, the points setup and `is_current`. Points, streaks and badges are already per year, so a new year starts from zero by itself. `promote_grades()` moves classes up in one step (dry run first, refuses to run twice). |
| Permissions | `profiles.permissions` holds the per-servant extra rights; `has_permission()` checks them. |

---

## 1. My children per servant

### Why (Assumed)
When a class has 2 or 3 servants, the absence follow-up list belongs to the
whole class, so each servant expects someone else to call. Children get missed,
or the same family gets called twice. Giving every child one named servant
makes someone responsible for each child.

### Brainstorm: how to split the children

| Option | How it works | Good | Bad |
|---|---|---|---|
| A. Manual split (recommended) | The admin, or any servant of the class, gives each child to one servant of the class. Children not given to anyone show under «من غير خادم». | Simple and clear. Matches how the servants already know the families. | Someone has to do it once per class each year. |
| B. Auto split | The app splits the children evenly (alphabetically or by area on the map). | No setup. | Ignores who knows which family; people will still swap. |
| C. Auto split, then edit | B as a starting point, with A to adjust. | Fast start, still correct. | Two ways to do one thing. |
| D. Claim when needed | No fixed split; a servant taps «أنا هتابعه» on a child in the follow-up list. | No setup. | Solves double calls, not missed calls: the children nobody claims are the problem. |

**Recommendation: C.** One button, «وزّع بالتساوي», gives every servant of the
class an even share by location (nearby homes go to the same servant, which also
helps home visits). After that, each child can be moved by hand.

### Design
**Data**
- New column `children.follow_servant_id uuid null references profiles(id) on delete set null`.
  One servant per child; null means nobody.
- Rule (checked in a trigger): the servant must be in `class_servants` for the
  child's class. When a child changes class, or a servant leaves the class,
  the field is cleared, and the child shows under «من غير خادم».
- Recorded in the change history like the other child fields (`change_history_card`).

**Server**
- `assign_follow_servant(p_child_ids uuid[], p_servant_id uuid)`: the admin,
  or a servant of that class, sets or clears the servant for many children in one call.
- `auto_split_follow(p_class_id uuid, p_dry_run boolean)`: splits the children
  who have no servant yet, grouping by location where it is known and by name
  otherwise. Dry run returns the split for a preview, like `promote_grades`.
- The Sunday follow-up push changes: a servant with children of their own gets
  "3 of your children were absent", naming them; the class-wide message only
  goes out for children with no servant.

**App**
- Absence follow-up screen: a new first chip, «ولادي» (on by default for a
  servant who has children), next to the class chips. In the class view, each
  child shows a small label with their servant's name.
- Child profile: a «الخادم المتابع» row, with change and remove.
- Class page: a «توزيع الافتقاد» card showing how many children each servant
  has, with a «وزّع بالتساوي» button and a list to move children between servants.
- Servant dashboard: the «محتاجين افتقاد» count shows the servant's own
  children first.

**Not in scope:** more than one servant per child, giving children to servants
outside the class, scoring servants on follow-ups.

### Open questions
1. Who can split and move children: only the admin, or every servant of the
   class? *Recommendation: every servant of the class, plus the admin.*
2. Should a servant still see the class's other absent children? *Recommendation:
   yes, under the «الفصل كله» chip, so a servant can cover when another is away.*
3. When a new child is added to a class, should they go to the servant with the
   fewest children, or stay «من غير خادم»? *Recommendation: stay unassigned and
   show a banner on the class page.*

### Plan
1. Migration `2026121X001_child_follow_servant.sql`: the column, the trigger,
   both functions, and the change to the Sunday push. Test on the dev database first.
2. `child.dart` model, plus `assign`/`autoSplit` in `child_repository.dart`.
3. The «ولادي» chip and servant label in `absence_followup_screen.dart`.
4. The row on the child profile (`child_profile_screen.dart` / `profile_tabs.dart`).
5. The «توزيع الافتقاد» card on the class page (`class_detail_screen.dart`).
6. The servant dashboard count (`servant_dashboard_screen.dart`).
7. Tests: split evenly with 7 children and 3 servants, the trigger clears the
   servant when a child changes class, a servant from another class is refused,
   and the push names only the servant's own children.
8. A `kWhatsNew` entry and the release notes.

---

## 2. Polls and RSVPs on announcements

### Why (Assumed)
Today the admin sends an announcement and then asks again on WhatsApp who is
coming to the meeting, the retreat or the trip, and counts the answers by hand.
The answers should land in the app, next to the read receipts it already shows.

### Brainstorm

| Option | Good | Bad |
|---|---|---|
| A. Fixed RSVP: «جاي / مش جاي / لسه مش عارف» | One tap, nothing to set up, covers most uses. | Can't ask "which day?". |
| B. Custom choices (2 to 6, one answer or several) | Covers RSVPs and real polls ("Friday or Saturday?"). | A little more to fill in when sending. |
| C. B, plus an optional comment | Captures "coming late" or "bringing 2". | More to read through. |

**Recommendation: B, with A as a one-tap preset.** In the compose screen,
«إضافة سؤال» lets you choose «تأكيد حضور» (fills in the three RSVP answers) or
your own choices. A comment box is left out for now.

### Design
**Data**
- `announcements` gets `poll_options text[] null` (null = no poll), `poll_multi boolean default false`,
  and `poll_closes_at timestamptz null`.
- New table `announcement_answers (announcement_id, user_id, choices smallint[], answered_at)`,
  primary key `(announcement_id, user_id)`. A servant can change their answer until it closes.
- Row level security: a person writes only their own answer, and only to an
  announcement that was sent to them (it has a `notifications` row with that `ref_id`).
  The admin reads all the answers.

**Server**
- `send_announcement()` gets `p_poll_options`, `p_poll_multi` and `p_poll_closes_at`
  with defaults, so older app versions keep working. The old signature is
  dropped in the same migration, as was done before.
- `answer_announcement(p_id, p_choices)`.
- `announcement_answers_summary(p_id)`: the count for each choice, the names
  behind each count, and «لسه ما ردوش» (people who got it and haven't answered).
- Optional: a «فكّر اللي ما ردوش» button that sends a push only to those who
  haven't answered.

**App**
- Compose screen (`announcement_compose_screen.dart`): an «إضافة سؤال» section
  with the RSVP preset or custom choices, one or several answers, and an optional closing time.
- Announcement card and dialog: the choices as buttons, your answer highlighted,
  and «غيّر ردك» before it closes.
- Admin: `announcement_reads_sheet.dart` becomes two tabs, «قرأ» and «الردود»,
  with counts, names per choice and «ما ردوش».

**Not in scope:** anonymous polls, polls sent to parents, polls that servants create.

### Open questions
1. Can only the admin create polls, or also servants with an extra permission?
   *Recommendation: admin only, like announcements today.*
2. Should a servant see the others' answers (for example, who's coming to the
   trip)? *Recommendation: counts only, not names.*

### Plan
1. Migration: the columns, the table, row level security, the new `send_announcement`,
   and the answer and summary functions. Test on dev.
2. The `announcement.dart` model and `announcement_repository.dart`.
3. The compose screen section.
4. Answering from the card and the dialog.
5. The answers tab for the admin, with the reminder to people who haven't answered.
6. Tests: refuse an answer after it closes, refuse an answer from someone who
   didn't get the announcement, change an answer, check the summary counts, and
   check an old app version can still send without a poll.
7. A `kWhatsNew` entry.

---

## 3. Saturday duty roster

### Why (Assumed)
The Saturday jobs (door, opening prayer, hymns, game, snacks, the microphone)
are handed out on the spot or in a WhatsApp group. Then someone forgets, or two
people prepare the same thing. One list with a reminder the night before fixes both.

### Brainstorm

| Option | Good | Bad |
|---|---|---|
| A. The admin fills in each Saturday by hand | Full control. | Weekly work for the admin. |
| B. Automatic rotation through a list of servants for each job, which the admin can edit (recommended) | Close to zero weekly work; the admin fixes a gap by changing the name. | When someone is away, the admin has to change it. |
| C. Servants sign up for open jobs | Fair and voluntary. | Some jobs never get taken. |

**Recommendation: B.** Jobs, rotation, edits by the admin, and the reminder.
**Covers and swaps are left out** (you said the «مين غطّى؟» part isn't needed):
if someone can't come, the admin changes the name on that Saturday.

### Design
**Data**
- `duty_roles (id, name, sort, is_active, scope)`, where scope is «الخدمة كلها»
  or one class. Examples: «الباب», «الصلاة الافتتاحية», «الألحان», «اللعبة», «البوفيه».
- `duty_role_members (role_id, servant_id, sort)`: who rotates through each job, in order.
- `duty_assignments (id, role_id, session_date, servant_id, edited_by, created_at)`,
  unique `(role_id, session_date)`. `edited_by` is set when the admin changes
  a name by hand, so the generator leaves that date alone.

**Server**
- `generate_duty_roster(p_year_id, p_weeks)`: fills in the next N Saturdays
  from the year's calendar (`attendance_sessions`), taking each job's members
  in turn. It skips breaks or holidays (إجازة / نشاط) and never overwrites a
  date that was edited by hand.
- Cron, Friday 7pm (the same time as the other reminders): a push to everyone
  on duty tomorrow, for example «بكرة عليك: الألحان».

**App**
- A new «جدول السبت» screen in More (`lib/features/duty/`): this Saturday's jobs
  with names, and the next 4 Saturdays below. For the admin: edit jobs and
  members, «املا الجدول», and a tap on any name to change it.
- Servant dashboard: a «دورك السبت ده» card showing the servant's job (read only).

**Not in scope:** covers, swaps and «مش هقدر»; scoring servants on their jobs;
children's jobs.

### Open questions
1. Is the list of jobs the same for the whole service, or different for each
   class? *Recommendation: allow both through `scope`, starting with whole-service jobs.*
2. Which jobs do you actually use? *I'll add the five examples above as a starting set you can edit.*

### Plan
1. Migration: the three tables, row level security (everyone reads; only the
   admin edits), the generator function and the Friday cron.
2. A `duty.dart` model and `duty_repository.dart`.
3. The «جدول السبت» screen and the admin editor.
4. The «دورك السبت ده» card on the servant dashboard.
5. Tests: the rotation skips breaks, it doesn't overwrite hand edits, a servant
   can't edit the roster, and the Friday reminder only goes to people on duty.
6. A `kWhatsNew` entry.

---

## 4. Year-end wizard

**Built 2026-12-03 on branch `feat/year-end` (dev database only, not committed).**
Where it differs from the text below: certificates are drawn with Flutter's text
engine on a canvas (only the `pdf` package is new, no `printing`), carry the
service logo and a verse (1 Tim 4:12); «قفل السنة» is a button on the current year's card in
«سنوات الحضور» (not a More entry), and its screen shows the wizard from a month before the end, otherwise the
saved certificates; `promote_grades` is dropped.

### Why (Assumed)
Closing a year is several separate jobs today: add the next attendance year,
run the class promotion, check the archived 6th-grade classes, and thank the
year's champions. A guided flow makes sure nothing is forgotten or run twice.

What the code already does: points, streaks and badges are per
`attendance_years` row, so **no points reset is needed**. A new year starts from
zero. `promote_grades()` already has a dry run and refuses to run twice.

### Brainstorm

| Option | Good | Bad |
|---|---|---|
| A. A checklist screen: each step links to the existing screen, then shows ✓ | Cheap, reuses everything. | Still several screens. |
| B. A step-by-step wizard with a preview at every step and one confirm at the end (recommended) | Hard to get wrong. Shows everything before anything changes. | More work. |
| C. One "close the year" button | The fastest. | Too risky for something done once a year with no undo. |

**Recommendation: B.** Each step shows a preview; nothing changes until the last screen.

### Design: the steps
1. **Check the year.** Saturdays without attendance taken, children with missing
   info, preps not reviewed. Warnings only; you can continue anyway.
2. **The year's champions.** Worked out from the whole year's points by
   `year_end_awards()` (`class_champions` only ranks the current attendance run,
   so it isn't used). Choose who gets a certificate. Titles (**Assumed**):
   - «نجم السنة»: most points in the class (same rule as the badge).
   - «المركز التاني» / «المركز التالت»: the next two point totals in the class.
   - «مواظب»: present on at least 85% of the Saturdays whose attendance was saved.

   Ties share the title. A child with several titles gets one certificate per title.
   Before the end date the list is marked «لحد النهارده».
3. **Certificates.** One A4 page per certificate (name, class, year, title), all
   in one file to print. Each page is drawn as a Flutter widget, captured as an
   image and placed in the PDF, so Arabic letter joining and right-to-left come
   out as in the app (the `pdf` package's own Arabic text is not relied on).
   Needs the new `pdf` and `printing` packages. Works offline once the data is loaded.
4. **Next year.** The name, start and end dates, and the points setup copied
   from this year, with the same fields and checks as `AttendanceYearsScreen`.
   Nothing is saved here; the values are held until step 7.
5. **Promote the classes.** The dry run of `promote_grades()`, shown as a list
   of moves (3→4, ..., 6 → archived) for you to confirm.
6. **Servants.** Servants keep their class when it moves up. «مين هيكمّل مع
   الفصل؟» lets you move anyone to another class (or to none), including the
   servants of the 6th-grade classes and who serves the new 3rd-grade ones. A
   servant still has one class. The moves are held until step 7. If feature 1 is
   already built, a moved servant's «الخادم المتابع» is cleared by its trigger;
   this feature doesn't depend on it.
7. **Confirm.** One summary and one button. The new year, the promotion, the
   servant moves and the chosen awards are saved in a single server call
   (`close_year()`), so they finish together or not at all.

**The close button.** «اقفل السنة» stays disabled until the current year's end
date has passed (today after `end_date`, the same rule «نجم السنة» uses), with a
line under it saying from which day it can be used. `close_year()` refuses an
earlier call too (a dry run is still allowed).

**Data**
- `attendance_years.promoted_at timestamptz null`: set on the year being closed.
  This, not the class names, is what stops a second promotion.
- `year_awards (year_id, child_id, title, child_name, class_name, points, created_at)`,
  unique `(year_id, child_id, title)`; admin writes. The saved record of the
  winners, so certificates can be reprinted after 6th graders are set inactive
  (badges only count active children, so they can't be recomputed then).

**Server**
- `close_year(p_new_year jsonb, p_servant_moves jsonb, p_awards jsonb, p_dry_run boolean)`,
  admin only. The archive suffix is not a parameter: it is always the **closing**
  year's name. In one transaction, in this order:
  1. Refuse if the end date hasn't passed or `promoted_at` is set.
  2. Save the awards.
  3. Add the new year, not yet current.
  4. Archive the 6 classes and move 5, 4, 3 up.
  5. Make the new year current (creates its Saturdays for the moved classes only).
  6. Add the new 3 classes (they get the new year's Saturdays).
  7. Apply the servant moves and set `promoted_at`.

  The order matters: switching the year first would give the old 6 classes
  Saturdays in the new year; adding the 3 classes first would give them a whole
  past year. So `promote_grades`'s two halves (move up, add new classes) become
  separate internal functions.
- `year_end_awards(p_year_id)`: the proposed winners for step 2.
- `year_end_check(p_year_id)`: the counts for step 1.

**The old promotion path is removed.** `AttendanceYearsScreen` no longer offers
promotion after adding a year, and `promote_grades` is no longer callable by the
app (installed older versions get a refusal). It archived under the **new**
year's name, so the wizard would not have seen it and could promote twice. The
migration sets `promoted_at` on any year already promoted that way (found from
the archived class names; check by hand on dev and prod before release).

**Not in scope:** deleting old data, sending certificates on WhatsApp (could come later).

### Open questions
1. When does your year end and the next one start? *Needed to know when the
   wizard shows up. My suggestion: only in the last month of the current year,
   and only for the admin.*
2. Are the certificate titles and rules in step 2 right, including 85% for
   «مواظب»? *Recommendation: yes.*
3. Should the church's logo or the service's name go on the certificate?
   *Send me the image if so.*

### Plan
1. A trial certificate first: one page with a long Arabic name, saved and printed
   from the web build and Android. Don't build further until it looks right.
2. Migration: `promoted_at`, `year_awards`, the split of `promote_grades`,
   `year_end_check()`, `year_end_awards()` and `close_year()`. Test on dev with a
   copy of this year's data.
3. A `year_end/` feature folder with a screen per step, the certificates, and
   removing the old promotion offer.
4. An entry in More, shown in the last month of the year, admin only.
5. Tests: the close button is disabled and the server refuses up to and including
   the end date, running it twice is refused, the dry run changes nothing, a failure
   in the middle rolls everything back, and a new year starts every child at zero points.
   Also: an already promoted year is refused, no Saturdays are created for the
   archived classes in the new year or the new 3 classes in the old one, and
   awards stay readable after the 6 classes are archived.
6. A `kWhatsNew` entry.

---

## Order and releases

| # | Feature | Size | Why this place |
|---|---|---|---|
| 1 | My children per servant | Medium | Helps every week; builds on what exists. |
| 2 | Polls and RSVPs | Small to medium | Small change to announcements; quick win. |
| 3 | Saturday duty roster | Medium | New area; no covers or swaps. |
| 4 | Year-end wizard | Medium | Needed once a year; build it a month before the year ends. |

Each feature goes through: dev database and dev build («ship dev») → you try it
→ prod release with its own version (1.0.72, 1.0.73, ...) and a `kWhatsNew` entry.

**Clash to decide:** the UI prototype plan (Phase 1: shared components,
attendance, absence follow-up) is due to start next week. Feature 1 changes the
absence follow-up screen too. *Recommendation: do the prototype's Phase 1 for
that screen first, then add «ولادي» to the new design, so the screen isn't built twice.*
