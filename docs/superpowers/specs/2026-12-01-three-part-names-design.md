# Three-part names and servant birthday (approved 2026-12-01)

## Why
Names of servants and children should be ثلاثي, and a servant's birthday should always be known.

## Rules
- A name needs at least three parts. A compound name counts as one part: «عبد …», «أبو/أبي …», «أم …»,
  and «ماري/مار» before جرجس، مينا، يوحنا، مرقس، بقطر، يعقوب، أفرام.
  Builder's call: a girl whose **first** name is ماري keeps it as its own part.
- Required for new names (sign-up, invite, new child incl. «طفل جديد», Excel rows that add a child)
  and for any changed name. A stored short name left unchanged never blocks saving.
- Servant birthday: required on sign-up and invite. Edit screens cannot clear a saved one, and a servant
  without one can still save other changes.
- Servant mobile (added 2026-12-01): required on sign-up and invite; edit screens cannot remove a stored
  one, and a servant without one can still save other changes. No format check for servants.
- Existing Arabic-only checks stay where they are.

## Notification (database only, production migration applied only after asking)
- Saturday 5 PM Cairo: every active servant whose own name is short, or birthday or mobile is missing, gets
  `profile_incomplete` (opens بياناتي).
- Children with short names join «بيانات ناقصة» and the existing Saturday `missing_info` reminder
  (class servants for their class; admin and general servant for the service).
- The database does not refuse any name.

## Approaches considered
1. **Chosen:** one app validator; database only reminds.
2. Force completion on the next edit: blocks unrelated changes.
3. Database also rejects short names: same rule twice, must exempt undo and admin bootstrap.
