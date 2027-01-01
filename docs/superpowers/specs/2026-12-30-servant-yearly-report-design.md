# Simpler yearly servants' report («تقرير سنوي - الخدام»)

Approved 2026-12-30.

**Why:** the admin should see at a glance who is committed and who needs a follow-up.
Today's sheet has 14 columns, names the best servants as the ones to follow up, and
expects a visit and a confession every Saturday.

**Design**
- One sheet, grouped by class in the app's order, خدام عامين last (the user's choice after
  seeing the first version). A bar over each group names the class and its average
  commitment; inside it, best commitment first, ties by name. No filter buttons: sorting
  would mix the classes. Columns:
  الاسم، مدارس الأحد (من N)، اجتماع الخدمة (من N)، الافتقاد (من M)، الاعتراف (من M)،
  تحضير مقبول (من P)، متوسط الالتزام %، المستوى.
  - N = Saturdays held so far. M = calendar months with a held Saturday so far.
    P = held Saturdays that were not a نشاط ترفيهي.
  - Every practice's cell has two lines, «عدد المرات: 4» and «النسبة المئوية: 31%» (the
    user's wording). A خادم عام has
    only the count for preps, as no number is expected of them.
  - «قيد المراجعة» is added after the preps only when a prep is waiting.
- Commitment = the average of three shares: Sunday school ÷ N, meeting ÷ N, visits ÷ M.
  Each share stops at 100%. Confession and preps are shown with their own percentage, but
  not counted (confession taken out at the user's request, 2026-12-30).
- Levels keep their limits: ممتاز from 75%, جيد from 50%, محتاج متابعة below.
- Lines above the table: scope, Saturdays and export date; number of servants, average
  commitment (called that, not «متوسط الحضور») and how many are at each level; the
  follow-up names, weakest first, at most 8 then «و… آخرين»; what
  متوسط الالتزام means with an example, and what 100% asks for.
- Removed: rank and medals, the four percentage columns, the «اقرأني» sheet.
- Opens right to left, names on the right.
- Fits one page wide, landscape, when printed.
- Both places that export this report give the same file.

**Non-goals:** the monthly servants' report, the children's reports, and the percentages
on «تقييم الخدام». That screen still measures visits and confession per Saturday, so its
numbers will differ from the report's.

**Known limit:** production has no servant marks at all on the 6 Saturdays before
7 November 2026 (checked 2026-12-30). The user chose to count all 13 held Saturdays
anyway, so on that day's data everyone is still under 50% (best about 44%).

**Approaches**
1. All four activities, visits and confession once a month (chosen first, confession
   later taken out of the average but kept in the table: all four was the
   user's choice; once a month is proposed, matching the visit badge's rule).
2. Attendance only: easier to explain, but visits and confession would not count.
3. All four every Saturday (today): a target nobody is expected to reach.

**Tests:** the monthly target and its 100% cap, no Saturdays yet, weakest-first names,
the class groups and خادم عام, «قيد المراجعة» shown and hidden; the two existing tests of this
sheet are updated.

## خدام ولاد / خدام بنات (added 2026-12-30)
- A filter on «تقييم الخدام», in its export sheet and on «تقارير Excel», for the yearly and the
  monthly servants' reports. A full-width switch, الكل / خدام ولاد / خدام
  بنات, with counts on the screen. The sheet starts on the side the screen shows, offers only that
  side's classes, and each report says what it will hold. The orders sit behind one button.
- The side is what the name of the served class says («3 ولاد»); a servant with no such class
  goes by their saved gender. With neither, they appear only when no side is chosen.
- It works together with the class filter, and the sheet names the chosen side.
