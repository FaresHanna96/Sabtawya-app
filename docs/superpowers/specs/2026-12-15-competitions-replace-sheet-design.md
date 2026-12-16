# المسابقات replaces the grades sheet (design)

Written 2026-12-15. The screens follow the clickable prototype:
[Figma](https://www.figma.com/design/ytyfd637eyAkDOTnLBcy7D), with a picture
of each page in `docs/prototype/competitions/` (names there are made up).
One change since (user, 2026-12-15): there is no «إعداد السنة» page. Papers, stages,
levels, the first Saturday and the import are all in «المسابقات». The picture
of that page is deleted, and the settings icon in the other pictures goes.
"My call" marks a choice the user has not confirmed yet; section 9 lists them.

## 1. Intent

The weekly Luke competition is graded in a Google sheet («Luke grades
2026-2027»). The app already has «المسابقات», but it only knows separate
papers and one running total. The sheet knows more: four stages, a level
per stage and for the year, and a summary per class. The app takes over the
sheet's job, the sheet's marks are brought in once, and the sheet stops.

## 2. Goals, non-goals, anti-goals

Goals
- A year has **stages**, each with its **papers**, one paper each Saturday.
- A child has a total and a **level** per stage and for the year.
- Ranking by class and by stage; a class summary; who hasn't handed in.
- The sheet's 616 marks come in through a preview, with nothing guessed.
- Today's faults fixed: saving fails halfway when someone else entered a
  mark; leaving the marks page loses typing without a warning; papers have
  no year; equal totals get different places; a vague message when two
  papers share a date.

Non-goals
- Class servants seeing marks. They see nothing, as today.
- Reading the Google sheet live, or writing back to it.
- Children or parents seeing anything; طايو for competitions.
- Half marks. The sheet has none, and the app takes whole numbers.

Anti-goals (failure even if it "works")
- A child gets another child's marks in the import.
- Two people saving the same paper wipe each other's marks.
- The year level sits at «مستوى تالت» all year because papers that
  haven't happened yet count against the child.
- Thirty papers created at once send everyone thirty notifications.

## 3. Approaches considered

1. **Extend «المسابقات» (chosen).** Marks, permissions, export and the
   child's card are already there. Papers get a stage.
2. **A separate «درجات لوقا» page.** Two places for the same marks.
3. **Read the Google sheet from the app.** Keeps the sheet alive, needs
   Google sign-in, breaks when a column moves, and doesn't work offline.

Calculation: totals, levels and places are worked out in the app from the
marks, in one class every page uses (`CompetitionBoard`). Nothing calculated
is stored, so nothing can drift. A full year is about 5,400 marks, which the
app already reads in pages of 1,000.

## 4. Rules

**Counting**
- A paper **counts** once it has its first mark. Papers without marks count
  for nobody.
- Percentage = the child's marks ÷ the full marks of the counted papers.
  The same rule for a stage and for the year (year: decided by the user).
- A blank is "not handed in". A zero is handed in.
- A paper outside any stage counts in no total. It is listed under «من غير
  مرحلة».

**Levels** (from the sheet's «المستويات» tab, editable per year)
- «مستوى اول» from 85%, «مستوى تانى» from 50%, «مستوى تالت» from 1%,
  otherwise «بدون مستوى». The comparison includes the limit itself: 68 of 80
  is exactly 85% and is «مستوى اول».
- A stage with no counted paper shows «لسه», not a level.

**Places**
- Highest total first. Equal totals share a place and the next is skipped
  (1, 1, 3), counted inside the classes being shown.
- A child with no mark in what is shown is not in the ranking. They appear
  in the class summary as «بدون» and in the not-handed-in list. *My call.*

**Who is counted**
- The current year: active children, under the class they are in now.
- A past year: the children who have marks, under the class name saved on
  the mark (classes are renamed at «قفل السنة»). *My call.*

**Dates**
- One paper each Saturday (decided by the user). Saturdays in
  `lesson_breaks` (إجازة or نشاط) are skipped.
- Adding or reordering never moves a paper that has marks. A paper without
  marks keeps its date unless a new paper before it pushes it later.
- The first Saturday can change only while no paper has marks.
- «تأجيل أسبوع» moves the next paper and every later one to the following
  free Saturday. «تقديم أسبوع» in the same menu undoes a mistake. *My call:
  the second one was not in the prototype.*
- A holiday added later does not move papers by itself. The next paper's
  card says «السبت ده إجازة» and offers «تأجيل أسبوع». *My call.*

**Marks**
- Whole numbers from 0 to the paper's full mark. The server refuses more.
- Saving sends only what changed. Anyone who enters marks may correct or
  remove any mark (decided by the user), and the mark keeps the last saver.
- Saving offline keeps working as today: the changes wait in «المزامنة».
- A paper's full mark can't drop below a mark it already has.

**A new year** starts with no stages. Last year's stay readable. «قفل السنة»
needs no new step.

## 5. Who does what

| | Admin | General servant | Servant with «المسابقات» | Servant |
|---|---|---|---|---|
| See the pages, enter and correct marks | ✓ | ✓ | ✓ | — |
| Add and manage papers and stages, move a week, change the levels | ✓ | ✓ | ✓ | — |
| Delete a paper that has marks | ✓ | — | — | — |
| Import from the sheet | ✓ *(my call)* | — | — | — |

The database enforces this, as everywhere else. The import is admin-only
because it can delete the old test competitions.

## 6. Screens

### 6.1 المسابقات (`papers.png`)
- Three tabs: **المسابقات | الترتيب | ملخص الفصول**. The header has
  export and a menu with «استيراد من شيت الدرجات» (admin only).
- The first card is the next paper without marks: date, name, «تأجيل أسبوع»,
  and a menu with «تقديم أسبوع» and «تعديل».
- One card per stage: name, how many papers, dates, «من 80». A row shows the
  date, the name, and «سلّموا 89 من 179» with a bar. The stage holding the
  next paper and the latest marked stage start open, the others closed.
- A tap opens the marks page.
- **«إضافة مسابقة»** floats over the list, as today, and each stage card ends
  with «+ مسابقة». The form asks for the name, the stage (one of the year's, or
  «مرحلة جديدة» with its name) and the full mark (10 unless changed). It
  shows the Saturday the paper will get, and which later papers move, before
  saving. The year's very first paper asks for its Saturday; editing that paper
  changes it, with all the dates after it, while no paper has marks.
- A paper's menu: تعديل (name, full mark, stage), قدّم / أخّر in the order, and
  حذف. A stage's menu: تغيير الاسم, قدّم / أخّر, and حذف when none of its papers
  has marks. A paper that has marks can be deleted by the admin only.
- If someone else changed the papers meanwhile, saving is refused with «حد
  تاني عدّل المسابقات. افتح الصفحة تاني».
- The last card is «المستويات»: «اول من 85% • تانى من 50% • تالت من 1%», the line
  «النسبة = مجموع الدرجات ÷ درجات المسابقات اللي اتعملت», and «تعديل».
- With no papers yet: «لسه مفيش مسابقات السنة دي», «إضافة مسابقة», and for the
  admin «استيراد من شيت الدرجات».
- A year picker shows only when more than one year has papers.

### 6.2 الترتيب (`rank_year.png`, `rank_class.png`)
- السنة or one stage, and the class filter the other pages use.
- A line says what is counted: «السنة لحد دلوقتي: 8 مسابقات من 30، الدرجة من
  80».
- Each row: place, name, level, class, papers handed in, total, percentage.

### 6.3 ملخص الفصول (`summary.png`)
- «المستويات»: per class the number of children and how many are اول / تانى /
  تالت / بدون, with a total row. A tap on a class opens its ranking.
- «اللي سلّموا»: per paper how many handed in. A tap opens 6.4.

### 6.4 Not handed in (`missing.png`)
- Children without a mark in this paper, by class, with how many papers of
  the year they did hand in, and «سجّل الدرجات».
- Only for a paper that counts. Before its first mark, everyone is "not
  handed in", which says nothing.

### 6.5 Marks (`marks.png`)
Today's page. New: «عندك تغييرات ما اتحفظتش» when leaving with changes, and a
count of changes on the save button. Reloading keeps what is typed.

### 6.6 (dropped)
«إعداد السنة» was a page here; everything in it moved to 6.1.

### 6.7 Import (`import.png`, `import_done.png`)
1. Pick the `.xlsx`. The app reads the «الدرجات» tab: not «App», whose
   cells are formulas.
2. The preview shows the number of marks and papers, how many names matched,
   and the names that didn't. Every name that didn't match needs a choice
   before saving: **link** to a child or **skip**.
3. The first Saturday. The suggestion puts the last graded paper on the last
   Saturday that has passed, skipping إجازات. A graded paper can't fall in
   the future. The page lists each graded paper's date.
4. Competitions already in the app without a stage (the old tests) are
   listed, ticked for deletion. An unticked one stays and keeps its Saturday.
5. Saving does everything together or nothing.
- Cells that aren't a whole number from 0 to 10 are listed and left out.
- Importing again only adds what is missing. A mark that differs from the
  app's is listed, and the app's stays. *My call.*

### 6.8 (dropped)
Nothing about the competitions is added to the class page or the child's
profile; it all stays in «المسابقات». The card already in the profile is left
as it is.

### 6.9 Export
An Excel file like the sheet: «الدرجات» (child, class, each paper, stage total
and level, year total, percentage, level), «ملخص المستويات», «المستويات». The
whole year or one stage. Values, not formulas. Today's per-paper export stays
as the third choice, «مسابقات بعينها».

## 7. Data

- `competition_stages`: id, year_id, position, name. One position per year.
- `competition_levels`: year_id (key), first_pct, second_pct, third_pct.
  No row means 85 / 50 / 1.
- `competitions`: new `stage_id` (empty = no stage). `year_id` is always
  filled, from the date when the app leaves it out.
- `competition_marks`: new `class_name`, the child's class when the mark was
  first saved.
- Old app versions keep working: the tables they write to stay, and what
  they leave out is filled by the database.
- Writing stages, levels and dates goes through database functions that do
  all or nothing. Marks keep going straight to the table, because the app
  can queue that offline and can't queue a function call.
- New tables join the weekly backup.

## 8. Order of work

1. The fixes to today's pages.
2. Stages, levels, the new papers tab.
3. The import. **The sheet is still the record until this is live and its
   numbers match.**
4. Ranking, class summary, export.

Each part goes to the dev app first, with made-up children. The real sheet is
never committed or put on dev: it holds children's names.

Check after the real import: 616 marks; handed in 89, 71, 89, 90, 75, 79, 71,
52; stage 1 levels 29 / 37 / 56 / 57. Those are the sheet's numbers on
2026-12-15; compare with the sheet as it is on the day. Skipped names and
children who aren't active lower them.

## 9. My calls, to confirm while reading

1. Children with no marks are not in the ranking.
2. Past years use the class name saved on the mark.
3. «تقديم أسبوع» beside «تأجيل أسبوع».
4. A holiday added later warns instead of moving papers.
5. Only the admin imports. (That everyone who manages competitions can add
   papers and stages was confirmed by the user, 2026-12-15.)
6. Importing again never overwrites a mark in the app.
