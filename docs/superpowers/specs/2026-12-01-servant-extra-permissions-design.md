# Extra permissions for a servant (صلاحيات إضافية)

Date: 2026-12-01 · Status: approved 2026-12-01

## Intent

أمين الخدمة wants to give a chosen خادم some of the rights of a خادم عام,
one by one, while the خادم keeps their class and stays a خادم.

Today a person is either one or the other: selecting «خادم عام» on the
servant's data screen removes their class and makes that class's children
read-only for them.

## The four switches (agreed)

| Key | Arabic label | What it adds, for classes the servant does **not** serve |
|---|---|---|
| `view_all_classes` | كل الفصول | See classes, children, attendance, reports and class health |
| `attendance_all` | حضور كل الفصول | Take attendance (and the absence alerts that follow it) |
| `competitions` | المسابقة | Open and edit competitions, give marks; change or remove only their own marks |
| `events_all` | رحلات كل الفصول | See and record event bookings and payments for any child |

## Rules

Agreed:

- Own class: nothing changes (add / edit children, photos, visits, health notes).
- Other classes: read-only, except what a switch adds.
- `attendance_all` and `events_all` turn on `view_all_classes`.
- Each switch brings its related notifications.
- Only the admin changes the switches.
- A خادم عام stays exactly as today.

My calls (please check):

- `competitions` also turns on `view_all_classes`: marks cannot be given to
  children the servant cannot see.
- Turning `view_all_classes` off turns the other three off.
- The person is still labelled خادم / خادمة; the admin's servants list adds a
  small «صلاحيات إضافية» tag. Counts and announcement audiences still treat
  them as a خادم.
- They keep the خادم home page and the «أنشطتي» tab. Quick actions and المزيد
  gain «المسابقة» when that switch is on.
- Screens that filter by class (attendance, absence follow-up, birthdays,
  missing data, reports) open on their own class; other classes are a choice.
- Changing the person to خادم عام or أمين الخدمة clears the switches.
- A servant with no class can be given switches too.
- Locked Saturdays and no-lesson days stay as for any non-admin.

## Goals / non-goals / anti-goals

- Goal: the admin sets the switches on the servant's data screen; they apply
  the next time the servant's app loads or refreshes its profile.
- Non-goals: switches at invite or sign-up approval; new kinds of permission
  (managing servants, adding classes, editing other classes' children);
  changing what a خادم عام can do.
- Anti-goals: a switch that only hides or shows buttons (the database must
  enforce every one); a servant able to change their own switches; a servant
  losing anything they can do today.

## Approaches

1. **List of permissions on the servant (chosen).** Role stays `servant`; a
   list on the profile holds the switches. Allows any combination and keeps
   the class.
2. Change the role to خادم عام and let them keep a class. Less work, but all
   or nothing, so it cannot do "choose which privileges".
3. A separate permissions table. Same behaviour as 1 with an extra join in
   every access rule; four fixed switches do not need it.

## Design

### Database (one migration)

- `profiles.permissions text[] not null default '{}'`, with a check that it
  holds only the four keys and that any of the other three implies
  `view_all_classes`.
- `has_permission(key text) returns boolean`, security definer: true when the
  signed-in profile is active and is `general_servant`, or is `servant` and
  holds the key. A second form taking a profile row is used by notification
  queries.
- `profiles_guard()` refuses a change to `permissions` by anyone but the admin.
- Every live use of `is_general_servant()` becomes the matching key:
  - `view_all_classes`: select on classes, children, attendance sessions and
    records; `class_health`.
  - `attendance_all`: insert / update on attendance sessions and records;
    `check_absence_alerts`.
  - `competitions`: competitions and competition marks.
  - `events_all`: event payments and reservations (select, insert).
- `can_access_class()` is **not** changed: it guards editing children, photos,
  visits and health notes, which stay with the own class.
- Find the live definitions in the database, not only the newest migration
  file, and cover any other function or view that names the general servant.

### Notifications

Queries that pick recipients by `role = 'general_servant'` use the key:

- `view_all_classes`: service-wide absence follow-up, missing data and
  incomplete-data reminders, all-grade lesson changes, service-wide birthdays.
- `competitions`: new competition.

Nobody receives the same reminder twice: someone who already got the own-class
one that day is not sent the service-wide one (my call).

### App

- **The main trap:** `session.myClasses` is "every class the database shows
  me", and much of the app reads it as "the classes I serve". Add the served
  class ids to the session (from `class_servants`) and use them wherever the
  meaning is ownership: editing children, health notes, class management,
  «أنشطتي», lesson prep, shared files, home page, default class filters,
  notifications routing.
- Ask the session by ability (`canViewAllClasses`, `canTakeAttendance(classId)`,
  `canManageCompetitions`, `canHandleEvents(classId)`,
  `canEditChildren(classId)`) instead of testing `isGeneralServant`.
- Attendance: a sheet the servant may not take is shown read-only, including
  in the «كل الفصول» view; adding a new child is offered only for the own class.
- Events: booking and payment controls only for children they may handle.
- Classes tab: own class first, then the rest.
- Servant data screen: a «صلاحيات إضافية» card with the four switches, shown
  only for a servant (not خادم عام, not admin), applying the dependency rules
  as they are tapped.

### Older app versions

An old build would treat the extra classes as the servant's own and offer
edits the database refuses. Ship as a forced release, and give switches only
after it is out.

## Testing

- SQL test in `supabase/tests`: for each switch, what is allowed and refused
  for a servant with it, without it, deactivated, and for a خادم عام; a servant
  cannot set their own switches.
- Flutter tests: session abilities, switch dependencies on the data screen,
  read-only attendance sheet for a non-permitted class, own-class defaults.
- Integration checks in `test_dev` against the dev database. Dev first;
  production only at release.

## Left to the builder

Layout details, Arabic helper text under each switch, how served classes are
cached for offline use, migration file name and function signatures.
