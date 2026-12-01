# Sides plan: boys' and girls' sides (draft, postponed 2026-12-01)

Status: **not approved, not started.** Parked for later. Confirm the proposals and open points below
before writing the implementation plan.

## Intent
Separate خدام الولاد and خدامات البنات, each with their own admin, who sees only what relates to that
side. Existing production data and database move into the new setup.

## Decided by the owner
- The side follows the person's **own gender**.
- Admins have a gender: أمين خدمة (boys' side) / أمينة خدمة (girls' side).
- General servants have a gender too and belong to that side.

## Proposed, not yet confirmed
- One overall account sees both sides and handles attendance years, new-year promotion, backups,
  app updates and wrong-side fixes.
- General servants keep today's permissions, limited to their side.
- The database enforces the sides (see Approaches).

| Account | Sees and manages |
|---|---|
| Side admin | Their side's classes, children, servants, sign-up requests, reports, notifications |
| General servant | Their side's classes and children, today's permissions |
| Servant | Their own class, as today |
| Overall account | Both sides and the service-wide jobs |

Shared things:
- Both sides: attendance year, lesson schedule and materials (both side admins edit), prayers,
  message templates.
- Per side: announcements, events, competitions. `competitions.week_date` is unique today, so it
  becomes unique per side.
- Existing events and competitions stay visible to both sides.

## Approaches
1. **Proposed:** one app and database; people and classes carry a side; row level security blocks the
   other side. Most work, since many policies and functions rely on `is_admin()`.
2. App-only filtering: quick, but the other side's data can still be fetched.
3. A separate app and database per side: every update, backup and shared lesson done twice.

## Production data on 2026-12-01 (read only)
- 8 classes; each holds children of one gender only, matching its name («3 ولاد», «3 بنات», …).
  There is no gender column on `classes`.
- Every servant with a saved gender serves a class of that gender.
- Accounts without a gender: 3 admins (one hidden), 2 general servants, 2 active servants
  (one in «3 ولاد», one in «6 ولاد»). Re-check before migrating.

## Phases
1. Database: side on classes, events, competitions; permission rules, views, functions,
   notifications, monthly report and other edge functions.
2. Data migration: class side from its name; owner gives the missing genders and names the overall
   account.
3. App: gender required, أمين / أمينة titles, side switch for the overall account, hide side filters
   that no longer apply.
4. Dev testing: automated tests that neither side can read or change the other, exports and reports
   included.
5. Production: backup, migrate, forced update. Only after the owner approves.

## Open points
- Is there an overall account, and which one?
- Who edits lessons and materials?
- Are events and competitions separate per side?
