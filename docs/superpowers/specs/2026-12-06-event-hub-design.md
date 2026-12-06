# Event hub: events become the outer feature, payments one tab inside

Date: 2026-12-06 · Status: draft, waiting for approval · Prototype: `docs/superpowers/prototypes/events-hub.html`

## Why
Today an event (رحلة / نشاط) is only a payment screen: the detail page is the
children list with money. But running a trip is more than collecting money:
somebody books buses, somebody prepares games, and أمين الخدمة wants to see
that each part was prepared and review it, like he does for lesson preps.
So the event becomes a hub; payments is one part of it.

## Goals
- Event detail = hub with 4 tabs: **نظرة عامة، المسؤوليات، التحضيرات، الدفع**.
- **Responsibilities**: named jobs for the event (transport, food, games,
  first aid, prayer), each assigned to one or more servants, with a deadline
  and a done tick.
- **Servants run their own responsibilities.** Admin assigns, then the
  assignee: moves it مطلوبة / شغال عليها / تمت, writes progress notes, keeps their
  own checklist of sub-items (shown as ✔ 2/3 to admin), can **hand it over** to
  another servant or **add a helper** (admin and the new servant are notified,
  admin can reassign back), and can **add responsibilities for themselves**
  (flagged «أضافها الخادم», admin notified).
- **Preps are spiritual preps, like lesson preps, and a different thing from
  responsibilities** (responsibilities = logistics: buses, food, games; preps =
  the spiritual content: the trip's word, a reflection, a saint's story, hymns).
  Not linked to a job. **Preps are assigned, not self-started**: admin requests
  a prep on a topic from a servant, with a brief and a deadline. The servant
  fulfils it (photos/PDF + note); admin reviews: accept / send back with a
  comment / servant resends. Statuses: مطلوب → قيد المراجعة → يوجد تعليق / مقبول,
  same colours and timeline as lesson preps. A servant has no "new prep" button.
- **Notifications forwarded at every step** (see Notifications).
- **Games live inside Responsibilities**: «الألعاب والمسابقات» is just a job
  (with a quick template), assigned to a servant like any other, with its own
  prep. No separate games section.
- **Overview** answers "what needs me?" and shows progress for all three parts.
- Payments keep working exactly as today, moved into the Payments tab.

## Non-goals / anti-goals
- No change to payment rules, balances, reservations, Excel export, WhatsApp.
- Not a general task manager (no sub-tasks, no comments threads on tasks).
- Must not make the simple case heavier: an event with no responsibilities
  still opens and works; a servant who has nothing assigned sees no clutter.
- Boys/girls sides plan stays out (postponed).

## Approaches considered
1. **Hub with tabs inside the event (chosen).** One place per event, payments
   screen reused as a tab. Cost: one migration + three UI areas.
2. Separate top-level «المسؤوليات» screen across all events. Rejected: loses
   the "everything about this trip" view the user asked for.
3. Reuse `servant_lesson_preps` for event preps (add `event_id`). Rejected: that
   table is keyed to an attendance session; a nullable mess. New tables that
   mirror it are cleaner and still reuse `PrepTimeline` / review sheet widgets.

## Design
**Data (new migration, dev first):**
- `event_responsibilities(id, event_id, title, note, due_date, state todo|doing|done, done_at, self_added bool, created_by)`
- `event_responsibility_items(id, responsibility_id, text, done, position)` (the servant's checklist)
- `event_responsibility_assignees(responsibility_id, servant_id)` (many servants per job)
- `event_preps(id, event_id, servant_id, assigned_by, title (the spiritual topic), brief, due_date, status assigned|pending|commented|accepted, admin_comment, reviewed_by, reviewed_at, submitted_at, created_at)` (a row exists from the moment admin assigns it)
- `event_prep_photos(id, prep_id, storage_path)` and `event_prep_events(id, prep_id, kind, body, author_id, created_at)` mirroring the lesson-prep timeline; files go in the existing servant-submissions bucket under `events/…`.
- RLS: everyone who can see events reads; only admins assign responsibilities and preps and review preps; an assignee runs *their own* job (state, notes, checklist, hand-over) and submits/resends *their own* prep.

**App:**
- `EventDetailScreen` becomes a tab shell; today's body moves unchanged into `EventPaymentsTab`.
- New `event_responsibilities_tab.dart`, `event_preps_tab.dart`, `event_overview_tab.dart`; review uses the existing review sheet (`PrepReviewSheet` generalised to take a prep-like value, so lesson-prep behaviour is untouched).
- Events list tile shows three small progress badges (jobs, preps, money) instead of the money badge only.
- Notifications: see below.
- Servant dashboard: "عليك في الرحلة" item when something is assigned/returned.

## Notifications (push + the in-app notifications list, tapping opens the right tab)
| When | Who gets it |
|---|---|
| Admin assigns / changes / removes a responsibility | the servant(s) |
| Admin assigns a prep | the servant |
| Servant changes a job's state / notes, or adds a job for themself | admins |
| Servant hands a job over or adds a helper | admins and the new servant |
| Servant submits / resends a prep | admins |
| Admin accepts or sends back a prep (with the comment) | the servant |
| Deadline is tomorrow and job/prep still open | the servant |
| Admin taps «ذكّره الآن» on an unanswered prep | the servant |
Built on the existing push edge function and `notification_router` (new routes
to `EventDetailScreen` tab). Dev first, prod with the release as usual.

## Permissions (decided: admin assigns)
- Create/assign responsibilities and preps: admin only (you said so).
- Assignee (and admin) edit state, notes, checklist, hand over / add helper; any servant may add a job for themself (self_added). Hand-over only to an existing servant. Submit a prep: only the servant it was assigned to.
- Review preps: admin only (same as lesson preps).
- RLS enforces all of the above, not just the UI.

## Plan (each phase shippable on dev; integration tests per phase)
1. Hub shell + Overview + payments moved to a tab. No DB. Tests: payments tab unchanged.
2. Responsibilities: migration, repository, tab, assign sheet, templates, assignment notification, tests (RLS + repo).
3. Preps + review: tables, assign-a-prep, upload, review sheet reuse, resend, review/submit notifications, tests.
4. Deadline reminders (scheduled), reminder button, list-tile badges, dashboard hint, What's-new entry.

## Open questions for you
1. Should a servant see *everyone's* preps in the event, or only their own (my pick: only their own; admin sees all)?
2. Deadline reminder: one push the day before enough, or also on the day (my pick: day before only)?
(Answered: assignment is by admin only; a prep exists only when assigned.)
