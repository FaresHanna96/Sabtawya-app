# «التوزيع» tab: easier to read and use (short design)

**Why:** the bus plan tab was hard to follow: an unlabelled `⊖ 3 ⊕`, two
bare pencils per bus, «من غير مسؤول» repeated in gold, the classes with no
bus only counted, class names that read like counts.

**Approved layout (2026-12-08):**

1. **Helpers first** (asked by the user): «بيساعد في التوزيع» row with
   names and «اختار» at the top of the card.
2. **Count row, labelled:** «عدد الأتوبيسات  [−] n [+]» (editors); the
   others see «n أتوبيسات».
3. **Missing classes by name:** one gold line «فصول لسه من غير أتوبيس: …»
   listing the booked classes on no bus. No bus at all → «لسه مفيش
   أتوبيسات: حدّد العدد».
4. **Each bus:** header «أتوبيس n · k طفل» with a status chip — «جاهز ✓»
   (leader and classes), «ناقص مسؤول», «مفيش فصول» or both.
   - «المسؤول»: the leader's name (tap to change), or an outlined
     «＋ اختار المسؤول» button.
   - «الفصول»: class names as chips plus «تعديل الفصول», or a
     «＋ ضيف فصول» button when empty.
5. **Read-only** (class servant, bus leader): same layout, no buttons;
   empty values say «لسه محدش» / «لسه مفيش فصول».

**Approaches considered:** a step-by-step wizard (count → classes →
leaders) was dropped: the plan is edited a bit at a time over days, so one
glanceable page fits better; a table per class was dropped: buses are the
unit people talk about.

**Unchanged:** data, server functions, permissions; only
`event_buses_card.dart`, `app_strings.dart` and tests change.
