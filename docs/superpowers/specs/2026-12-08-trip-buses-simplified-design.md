# Trip buses, simplified: one bus screen, no special bus jobs

Date: 2026-12-08 · Status: waiting for approval · Branch: `feat/trips-redesign`

## Why
Buses in a trip grew in steps (migrations 20261222014–020, all on dev only)
and now live in five places under four names: the «هيحتاج أتوبيسات» switch,
two locked jobs in «المهام» («حجز الأتوبيسات», «توزيع الأتوبيسات»),
`BusJobScreen`, `BusSetupScreen`, the «تسجيل الركوب» step and the trip-day
screen. Servants can't tell where buses are handled, and who may edit them
depends on being on a special job. The goal is that buses are **one thing in
one place**.

## Goals
- One «الأتوبيسات» screen per activity with two tabs: **«التوزيع»** (how many
  buses, which classes ride each, each bus's leader, the helpers) and
  **«الركوب»** (the boarding list, today's `TripDayScreen`).
- One way in: a «الأتوبيسات» step on the overview, and in the trip days the
  gold button opens the same screen on «الركوب».
- Who edits the plan is set on the bus screen itself, not through jobs.
- The seven bus migrations become one before they reach prod.

## Non-goals
- No change to boarding itself (ticking, bus chips, search, the counter), to
  the capacity check or to payments/bookings.
- No offline queue or batch ticking (a later item from the review).
- The rest of the overview (progress shown many ways) is a separate cleanup.

## Anti-goals
- Buses must not come back as special or locked jobs in «المهام».
- A servant with nothing to do with buses sees nothing new.
- An activity with «هيحتاج أتوبيسات» off shows no bus anything.

## Constraints
- Prod is at `20261215001`; dev has `20261222001`–`020`. Only dev has the bus
  migrations, so they can be rewritten.
- The working tree has uncommitted changes in `trip_day_screen.dart`,
  `event_prep_aids.dart` and their tests. They are kept: they get committed
  (by you) before this work starts, and the «الركوب» tab is built from
  `TripDayScreen` as it is after them.
- RLS / security-definer functions enforce every permission, not just the UI.
- Integration tests per feature (SQL test in `supabase/tests`, widget tests).

## Approaches

**Who edits the bus plan** (you picked B):
- A. Admin and trip leader only. Simplest, but no way to hand distribution
  to someone else.
- **B. Admin, trip leader, plus helpers they pick on the bus screen.** One
  small table; covers the leader delegating. ← picked
- C. Keep the distribution job as the source of permission, made by hand.
  Closest to today, but keeps buses tied to «المهام», the confusing part.

**Screen layout** (you picked A):
- **A. One screen, two tabs «التوزيع | الركوب».** Each user sees only the
  tab they use; late changes on the day are one tab away. ← picked
- B. One long page, plan above the boarding list. With 100+ children the
  plan is buried on the day.
- C. Two screens behind one entry. Still feels like two places.

## Design

### Who sees and does what
| Person | «التوزيع» | «الركوب» |
|---|---|---|
| Admin, trip leader | edit, pick helpers | tick everyone |
| Bus helper | edit (not pick helpers) | tick everyone |
| Bus leader | see own bus | tick own bus |
| Class servant (class on a bus) | see own class's bus | — |
| Anyone else | — | — |

A tab the person can't use is not shown; with one tab left there is no tab
bar. The screen opens on «الركوب» inside the trip window
(`isTripDayWindow`) when the person can tick, otherwise on «التوزيع».

### Data (one migration, `20261222014_event_buses.sql`, rewritten)
The final state only, written so it is safe to run on dev where 014–020
already ran:
- Tables `event_buses`, `event_bus_classes` (unchanged).
- New `event_bus_helpers(event_id, servant_id, added_by, created_at,
  primary key (event_id, servant_id))`, readable by staff, written only
  through the function below.
- `events.needs_buses` with its default trigger (from 018/019).
- `can_edit_buses(event)` = `can_manage_event(event)` or a helper row.
- `_can_check_in_all` = `can_edit_buses`; `can_check_in` adds the bus leader.
- New `set_event_bus_helpers(p_event, p_servants uuid[])`: admin or leader
  only; replaces the list; notifies newly added helpers through
  `_hub_notify` (opens the activity).
- `event_bus_list` (as in 020, plus a `helpers` list), `event_bus_state`,
  `set_event_bus_count/leader/classes`, `event_checkin_list`,
  `set_event_checkin`: their latest versions, checking `can_edit_buses`.
- Removed: `event_responsibilities.kind` and its check and unique indexes,
  `_ensure_bus_job`, `events_bus_job` trigger, `_bus_job_required`,
  `event_responsibilities_keep_bus` trigger, `set_responsibility_kind`, and
  `kind` in `event_job_list`'s output.

Dev only (inside the same file, a no-op on prod): before dropping `kind`,
the servants on a `bus` job become helpers of that activity, and the old
bus jobs stay as ordinary jobs. Then dev's history is tidied: rows
`20261222015`–`020` are removed from `supabase_migrations.schema_migrations`
so dev and the repo list the same migrations.

### App
- New `lib/features/events/buses_screen.dart`: `BusesScreen(event,
  initialTab)` with the two tabs.
  - «التوزيع»: today's `EventBusesCard` content plus a «بيساعد في التوزيع»
    row (names, and «اختار» for admin/leader, using the existing
    `pickServants`).
  - «الركوب»: today's `TripDayScreen` body (its own app bar and the
    «manage buses» icon go away; the screen's app bar shows the trip name).
- Overview: the «تسجيل الركوب» step is renamed **«الأتوبيسات»**, shown only
  with «هيحتاج أتوبيسات» on; done when every booked class is on a bus and
  every bus has a leader (today's `busesReady`); during the trip its note
  shows how many boarded. Tapping it opens `BusesScreen` for anyone with a
  tab to see; for others it does nothing. The gold trip-day button stays and
  opens `BusesScreen` on «الركوب». The step is found by a field, not by
  comparing its label text.
- «المهام»: bus jobs are ordinary jobs. Removed: the «توزيع الأتوبيسات»
  chip in the add-job sheet, `BusJobScreen`, `BusSetupScreen`,
  `isBusJob/isBusBooking/isBusKind`, `setJobKind`, the `canRemove` rule for
  bus jobs and their strings. The quick template «مواصلات» becomes
  «حجز الأتوبيسات», so booking a bus company is an optional normal job.
- `EventHubSummary.canEditBuses` stays (now meaning admin/leader/helper).

### Tests
- `supabase/tests/event_buses.sql`: a helper can edit and tick all; a
  non-helper servant can't edit; only admin/leader set helpers; a bus
  leader ticks only their bus; a class servant sees only their bus; a new
  helper gets a notification; no `kind` column and no auto-made jobs when
  «هيحتاج أتوبيسات» is turned on.
- Widget tests: `BusesScreen` tabs per role and the opening tab by date;
  helpers row; overview step label, state and where it opens; add-job sheet
  has no bus chip. Existing `trip_day_screen_test` and
  `event_buses_card_test` move to the new screen.

## Left to the builder
- Exact widget split inside `buses_screen.dart`, the helper notification's
  wording, and the order of steps in the plan.

## My calls (check these)
1. Helpers can edit and tick but can't add or remove other helpers.
2. A newly picked helper gets a notification; removed helpers don't.
3. On dev, servants on the old bus job become helpers; the old jobs stay as
   ordinary jobs.
4. «مواصلات» template is replaced by «حجز الأتوبيسات».
5. A class servant sees «التوزيع» (own bus only), not «الركوب».
