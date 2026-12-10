# معارض الطايو + أبطال الفصل (design)

Drafted 2026-12-09 from the clickable prototype
`docs/prototype/tayio-exhibition-prototype.html`, which is the reference
for every screen named here. "My call" marks a choice made while writing
that the user has not confirmed.

> **Changed 2026-12-10 (1.0.80), at the user's request.** A معرض is no longer
> open for a range of days: its creator picks the **one Saturday** it is held
> on, and may open it again on another Saturday («افتح المعرض تاني»). The من /
> لحد range is only the **period whose طايو counts**: طايو from outside the
> معارض periods can't be spent. What's left still carries to the next معرض and
> resets at «قفل السنة». In a year with no معرض there is no «معاه» and no
> «محفظة الطايو». See `20261225001_tayio_fair_saturday.sql`. Where the text
> below says otherwise, this wins.

## 1. Intent

Children collect طايو all year (attendance points + 10 per وسام). Today
the طايو only ranks them. The service wants to hold a «معرض الطايو»
whenever it likes, where children spend their طايو on gifts. The gifts
themselves are handled outside the app: the app only records **how many
طايو** each child spent and **who came**.

While designing this, «ابطال الطايو» was reorganised so طايو has one
clear home:
- المزيد's «ابطال الطايو» row becomes **«معارض الطايو»**.
- The ranking and its report tabs become **«أبطال الفصل»**, reached
  from the class page.

## 2. Goals, non-goals, anti-goals

Goals
- A manager (admin, general servant, or a servant with the permission)
  creates a معرض with a name and a range (من / لحد), at any
  time of the year.
- Servants record, for a child of their class, the amount of طايو spent,
  or that the child came without spending.
- Each معرض shows who came and who didn't, how much was spent, and each
  child's طايو earned in its range.
- Leftover طايو carries from one معرض to the next during the year, and is
  gone at «قفل السنة» (the new year starts from zero).
- «أبطال الفصل» holds the ranking and the three reports
  (تقرير الفصل / التقرير الشهري / الممارسات الروحية).

Non-goals
- A gift catalog, prices, stock or photos (removed on purpose).
- Children accounts or children recording for themselves.
- Notifications, exports or Excel for معارض.
- Changing how طايو, levels or أوسمة are calculated.

Anti-goals (failure even if it "works")
- Spending lowers a child's level, rank or «أبطال الفصل» numbers.
- A child spends more than they have, also when two servants record at
  once or a phone was offline.
- The same طايو counted in two معارض (overlapping ranges).
- A servant sees or records for another class's children.

## 3. Approaches considered

1. **A separate «معرض الطايو» page in المزيد** beside «ابطال الطايو».
   Simple, but the two pages repeat the same children and طايو.
2. **The معرض as a tab, or a card, inside «ابطال الطايو».** No
   duplication, but one screen carried a ranking, four reports and the
   معارض, and the user found it cluttered.
3. **Split by purpose (chosen):** «معارض الطايو» in المزيد (list of
   معارض, each with its page) and «أبطال الفصل» on the class page
   (ranking + reports). Each has one job, and the date filters don't
   collide: a معرض uses its own range, and «أبطال الفصل» has the free date
   filter.

Data: the طايو stays calculated, never stored. Spending is a separate
record per purchase, and the balance is *earned − spent*. That keeps
levels and rankings untouched and makes «قفل السنة» need no extra step.
The alternative, a stored balance updated on every attendance change,
was rejected: it drifts from the calculated طايو.

## 4. Rules

- **طايو earned** = the existing calculation (attendance points + 10 per
  وسام on the day earned; `BadgeBonus.between` already gives it for a
  date range).
- **طايو in a معرض's range** = طايو earned from its من to its لحد
  (capped at today). Shown on the معرض page, and the list is sorted by it.
- **معاه (can spend)** = طايو earned this year up to today − all spent this
  year. *My call:* this includes leftover from earlier معارض, which is how
  carry-over works. Example: earned 42 in the range plus 18 left over
  gives 60.
- **Spend:** a whole number > 0 and ≤ معاه. The **server** refuses more
  than معاه, not only the screen.
- **Came** = the child has at least one spend in that معرض, or a
  «حضر بس» mark.
- **Open** = today is between من and لحد, and the admin hasn't closed it
  early. Recording, «حضر بس» and cancelling happen only while open. *My
  call:* recording is open for the whole range.
- **Ranges** belong to one academic year, sit inside it, and never
  overlap another معرض of that year. The server refuses an overlap.
- **Cancel** a spend: a معرض manager (below), or the servant who recorded
  it, while the معرض is open. The طايو return. *My call.*
- **Undo «حضر بس»:** the same people, under the same rule. A child whose
  only spend is cancelled and who has no «حضر بس» counts as not came
  again.
- **After it ends** (decided by the user): recording stops when لحد passes
  or a manager closes it early. A manager can **reopen** it, for example to
  enter a paper list late, by undoing the early close or pushing لحد
  later (still no overlap). Then they close it again.
- **معاه below zero:** earned طايو can drop after a spend (a ملتزم badge
  that breaks takes its +10; attendance gets fixed). معاه then shows as
  **0**, new spends wait until the child earns again, past spends stay,
  and cancelling is still allowed. *My call.*
- **«قفل السنة»:** nothing to run. The new year has no spends, so معاه
  starts at 0, and the old year's معارض stay readable with that year.

## 5. Who does what

Decided by the user: **managers** of معارض are the admin, general
servants, and servants given a new extra permission («إدارة معارض
الطايو») on the servant permissions screen (on prod since 1.0.71). General
servants can also record, as they do attendance.

| | Admin | General servant | Servant with the permission | Servant |
|---|---|---|---|---|
| See «معارض الطايو» + a معرض's page | all classes | all classes | all classes *(my call)* | own class |
| Create / edit / close / reopen a معرض | ✓ | ✓ | ✓ | — |
| Record a spend, «حضر بس» | any child | any child | any child *(my call)* | own class |
| Cancel a spend / undo «حضر بس» | ✓ | ✓ | ✓ | own entries |
| «أبطال مدارس الأحد» in المزيد | ✓ | ✓ *(my call)* | — | — (class page only) |
| Class filter in «أبطال الفصل» / معرض page | ✓ | ✓ | ✓ on the معرض page | — |

Write rules are enforced in the database (RLS / RPC), as everywhere else
in the app; hiding a button is only a convenience. This is a deliberate
new write exception for general servants, next to attendance
(migrations `20261104012`, `20261104013`).

## 6. Screens

### 6.1 الرئيسية (both dashboards)
While a معرض is open, a gold card at the top shows its name, «باقي N
أيام», how many recorded so far, and «سجّل شرا ←». Tapping it opens that
معرض's page. Hidden otherwise.

### 6.2 المزيد
- In «التقارير والإكسل», the «ابطال الطايو» row becomes «🎁 معارض
  الطايو», with an «المعرض مفتوح» pill while one is open. Everyone sees it.
- «🏆 أبطال مدارس الأحد» row: admin (and general servant) only. It opens
  «أبطال الفصل» on «كل الفصول».

### 6.3 معارض الطايو (list)
- Rows: open first, then upcoming, then finished (newest first).
- Each row shows the name, «باقي N أيام · لحد …» / «بيبدأ …» / «من ← لحد»,
  a small bar, and «✓ جم x/y» (y = the children the viewer can see), plus
  a status pill.
- Admin: «＋ معرض جديد».
- **No date filter on this page or the معرض page.**

### 6.4 A معرض's page
- App bar: the name; a manager's «⋯» with تعديل، قفل المعرض دلوقتي and,
  once finished, «افتح المعرض تاني».
- Head: status, «الطايو من … ← …». Three boxes **الكل / ✓ جم / لسه ما
  جوش** (after it ends: «ما جوش») that also filter the list; tapping the
  same box again returns to الكل.
- «🪙 اتصرف N طايو» and «سجل الصرف (n) ›». That opens a sheet listing each
  spend (child, amount, who recorded it, date), with «إلغاء» where allowed.
- Class chips (managers) and a search by name.
- The list is sorted by طايو in the range. Each row shows the child, class,
  «🪙 معاه N», a «طايو الفترة» number, and a state: «✓ صرف N»,
  «✓ جه», a «سجّل» button (open), «ما جاش» (finished) or nothing
  (upcoming).
- An upcoming معرض says «التسجيل بيفتح يوم …».
- A «🪙 سجّل شرا» button while open.

### 6.5 Recording
1. **Pick the child:** search, class chips (admin), and each name with معاه
   and «✓ حضر» if already came. This step is skipped when starting from
   a row.
2. **Amount:** a large number field, chips +5 / +10 / +20 / +50 / «كله» /
   «مسح», and a live «هيفضل معاه N — بيترحّل للمعرض الجاي». More than معاه
   shows «معاه N بس» and disables the confirm.
   - «تأكيد — اخصم N طايو» confirms.
   - «حضر بس — ما صرفش» marks came without a spend; it's hidden once the
     child came.
3. **Done:** the amount spent, what's left, and that the rank didn't
   change. Then «مخدوم تاني» (back to the pick step), «افتح صفحة …» or
   «رجوع للمعرض».

### 6.6 New / edit معرض (managers)
- Fields: name, «الطايو من», «لحد». A note says the معرض counts each
  child's طايو in this range, recording is open for all of it, ranges
  can't overlap, and leftover carries over and resets at «قفل السنة».
- Reopening a finished معرض means pushing لحد later or undoing an early
  close.
- An overlap is refused with «الفترة دي داخلة في «X» (من ← لحد)». من must
  not be after لحد.
- *My call:* a معرض with spends can still be edited, but its range can't
  move past a spend's date.

### 6.7 Child page («نظرة عامة»)
- New card **«محفظة الطايو»**: كسبهم السنة دي / صرفهم / «يقدر يصرف
  دلوقتي». Below it, every spend (معرض, date, amount, who recorded), and
  «سجّل شرا في «…»» while a معرض is open.
- The rank on the points card reads «#N في الفصل ›» and opens «أبطال
  الفصل» on that class with the child highlighted. *My call:* this
  replaces today's `ClassOrderScreen`.

### 6.8 Class page
In «متابعة الفصل», the «ابطال الطايو» link becomes **«🏆 أبطال الفصل»**,
beside «أبطال الالتزام» (unchanged). It opens «أبطال الفصل» on this class.

### 6.9 أبطال الفصل (today's `ReportsScreen`, renamed)
- Title: «أبطال فصل X» for one class; **«أبطال مدارس الأحد»** with all
  classes (the admin's view, and the name of its المزيد row).
- Tabs: **الترتيب** (today's «التقرير العام») / تقرير الفصل / التقرير
  الشهري / الممارسات الروحية.
- Class filter: admin (and general servant) only. A servant sees their
  class.
- The date filter stays as today (PeriodRange on the first two tabs). The
  prototype also shows quick chips (السنة كلها / الشهر ده / الشهر اللي فات)
  and the filter on الممارسات. *My call:* keep today's behaviour and treat
  the chips as optional polish.
- الترتيب cards add «🪙 معاه N». Spending never changes the ranking.
- Export (⇪) stays as today.

## 7. Data (Supabase)

New tables, each with RLS:
- `tayio_fairs`: id, year_id → attendance_years, name, starts_on,
  ends_on, closed_at (null = not closed early; clearing it reopens),
  created_by, created_at.
  Checks: starts_on ≤ ends_on, the range is inside its year, and no
  overlap with another fair of the same year (exclusion constraint or
  trigger). Read: every signed-in servant. Write: managers (admin, general
  servant, or the new «إدارة معارض الطايو» permission).
- `tayio_spends`: id, fair_id, child_id, class_id (the child's class
  when recorded), amount int > 0, recorded_by, created_at. Read: `can_access_class(child's class)` (and general
  servant). Insert through one RPC that locks the child, checks the fair
  is open, checks access, and checks amount ≤ معاه (earned this year −
  spent this year), then inserts. Delete: admin, or recorded_by = me,
  while open.
- `tayio_fair_visits`: fair_id, child_id (primary key together), class_id,
  marked_by, created_at. The same read/insert/delete rules, no amount.

**Past years** (*my call*): «قفل السنة» deactivates and moves children, so
an earlier year's معارض are shown from their records only. Who came and
what they spent, grouped by the saved class_id, with no «ما جوش» list and
no «طايو الفترة». The current year's معارض use live children as described
above.

«معاه» on the server uses the same earned-طايو calculation as the app
(attendance points + badge bonus). The builder picks whether that's a
new SQL function or reuses `child_badges` / `class_leaderboard`, but
the app and the server must agree.

Offline: the app queues writes offline (`OfflineHttpClient`). A queued
spend can be refused on replay (balance used up, fair closed). It must
then show in «المزامنة» like other failed writes, and the screens must
not keep a spend the server refused.

## 8. Left to the builder

- Widget structure, provider wiring, file names, and how the fairs repo
  reads (one RPC per page or views).
- Whether «معاه» is computed in SQL and returned with the list, or in
  Dart from existing reads (it must match the server's check).
- Strings in `app_strings.dart`, in the app's Egyptian Arabic, as in the
  prototype.
- Tests (CLAUDE.md: integration tests per feature):
  - balance math with carry-over and the year reset;
  - overspend refused by the server, including two spends at once;
  - overlap refused;
  - a servant refused on another class;
  - came / not came counts;
  - cancel returns the طايو;
  - spending leaves rank and level unchanged.
- Release bookkeeping (kWhatsNew, apk.html) per the release rules, when
  it ships.

## 9. Still open

- The calls marked "my call" above, for the user to confirm while reading.
