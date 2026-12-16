# «المسابقات» made simple: مسابقة ← مرحلة ← ورقة

Design and plan in one. It changes the 2026-12-15 spec where they differ. Nothing of that work is on production yet.

**Why:** creating a stage was hidden in a dropdown, papers were added one by one, and the group the servants call «مسابقة إنجيل لوقا» did not exist.

## Names

| In the app | What it is | Example |
|---|---|---|
| مسابقة | the big group | إنجيل لوقا |
| مرحلة | a part of it | المرحلة التانية |
| ورقة | one Saturday's paper | لوقا 7 |

«الدرجة من» replaces «العلامة القصوى». No «من 30» badge, no «لسه».

## Pages

1. **«المسابقات»** (first page): the next paper with a big «سجّل الدرجات»; a card for each مسابقة (name, how many stages and papers); one button «+ مسابقة جديدة». Years as chips, as today. Import in the ⋮ at the top, admin only.
2. **«مسابقة جديدة»**: name, a card for each stage (name filled in, − / + for how many papers), «+ مرحلة», the first Saturday, and the list of papers with their dates. One save.
   - Papers are called «ورقة 1», «ورقة 2»… through the whole مسابقة; a tap renames one.
   - One each Saturday, skipping holidays. The first Saturday offered comes after every paper already planned.
   - Marks are out of 10; «الدرجة من» changes it for all of them.
3. **One مسابقة**: today's three tabs, for it alone: «الأوراق», «الترتيب», «ملخص الفصول». Export at the top. Levels, rename and delete in the ⋮.
   - «الأوراق»: its stages, each with «+ ورقة في المرحلة دي»; «+ مرحلة جديدة» at the bottom (name and how many papers, as page 2).
4. **One ورقة**: the marks, as today. Its ⋮ has named actions: تعديل، تأجيل أسبوع، تقديم أسبوع، حذف. No ⋮ on the rows of the list.
5. **Adding or editing a ورقة**: name, day, «الدرجة من», all filled in. Says which papers move with it, as today.

## Rules

- Still one paper each Saturday in the whole year, so مسابقات follow each other.
- Ranking, levels, class summary and export count one مسابقة (all of it or one stage). There is no total across two of them.
- Each مسابقة has its own levels, starting at 85 / 50 / 1.
- A مسابقة or a stage with marks can't be deleted. Permissions stay as they are.
- Import makes a new مسابقة (name filled in, can be changed). It runs once: to repeat it, the admin deletes that مسابقة first. For this one case the admin may delete a مسابقة that has marks, after a clear warning with the number of marks.
- Old papers from before stay in «أوراق قديمة» at the bottom of the first page, as today's «من غير مرحلة».

## What goes away

- The stage dropdown and «مرحلة جديدة» inside the paper form.
- Moving papers and stages up and down: renaming does the same job.
- Importing the same sheet twice, with its lists of differences and missing papers.
- The year's shared levels.

## Data

The three migrations `20261229001–003` are edited in place, because only dev has them. On dev the new tables are dropped and made again, which deletes the trial papers there.

- New table `competition_groups`: `id, year_id, position, name, first_pct, second_pct, third_pct`. It replaces `competition_levels`.
- `competition_stages` gets `group_id` (required, deleted with its group). Stage positions still run through the year.
- `competition_setup` / `save_competition_setup`: the same single save with its version check, now `groups → stages → papers`.
- `import_competition_marks`: takes one new group.
- `weekly-backup`: the new table's name.
- Version 1.0.81 keeps adding papers without a stage, as before.

In the app `CompetitionBoard` is built for one group with only its stages, papers and levels, so its calculations don't change.

## Tasks

Each one: the failing test first, then the code, then `flutter analyze` and the tests. Staged, not committed.

- [ ] **1. Database.** Edit the migrations and `supabase/tests/competition_*.sql`; rebuild on dev. Checks: two groups in order, levels per group, a stale save refused whole, a group with marks not removed by a save, permissions.
- [ ] **2. Data in the app.** Setup, planner, board and repository with groups; remove move-up/down. Checks: one board per group, dates after the last planned paper, holidays skipped, totals never mix two groups.
- [ ] **3. First page and «مسابقة جديدة».** Checks: one save creates everything, − / + changes the list, a renamed paper keeps its name, a holiday is skipped, leaving asks first.
- [ ] **4. The مسابقة page, the ورقة page and form.** Checks: add a paper and a stage, postpone and bring back from the paper's page, the change-meanwhile refusal.
- [ ] **5. Import and export for one مسابقة.** Checks: the import tests without the second-import cases; the export of two groups doesn't mix.
- [ ] **6. Try it on dev** at phone size as admin, servant with the permission and plain servant; the 1.0.81 build once more; full tests.

## Review Focus

1. Two people create a مسابقة at the same time: the second is told, and what they typed stays.
2. Deleting a مسابقة that just got its first mark: refused.
3. A paper in the first مسابقة is postponed and the second one follows it: its papers move too, and the person is told.
4. The year ends before the last paper's Saturday: the person is told before saving.
5. Marks waiting offline for a paper that was deleted: they fail alone (already tested).
