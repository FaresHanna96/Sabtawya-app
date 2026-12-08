# Trips: four simplifications (short design)

Approved 2026-12-08, from the trips study ("Overcomplicated" section).
Buses were done separately (2026-12-08-trip-buses-simplified-design.md).

## 1. One progress display, ordered by role
- The three header rings (المهام / التحضيرات / الدفع) go from every tab,
  with the code that folds them away on «الملخص».
- «الملخص» keeps «خطوات التجهيز» as the one display, with the readiness %
  beside its title. The separate readiness ring and the 5-bar strip go;
  the leader strip stays.
- Order: admin and leader → «مستني منك», steps, facts, «جاي معانا؟»,
  about. Everyone else → «مستني منك», «جاي معانا؟», facts, about; no
  steps.
- A trip with no jobs shows «مش مطلوب» for jobs (as preps), so readiness
  can reach 100%. No bookings stays "not started".

## 2. Less animation
- Stop: the leader avatar's endless spin, pulsing chips, the pulsing gold
  trip-day button, the one-by-one pop-in of the page's items.
- Keep: count/tick feedback and the all-paid celebration.
- Phones set to reduce motion get none.

## 3. Notes save by themselves
- Notes save when the sheet closes, and after a short pause in typing;
  the «حفظ» button goes. Only a changed note is sent.

## 4. The job sheet
- State: one «خلصت ✓» switch instead of «لسه / شغال عليها / خلصت».
  «شغال عليها» shows by itself once any checklist line is ticked. Jobs
  stored as «doing» keep it; nothing migrates.
- People: one «مين عليها» button instead of «غيّر مين عليها»,
  «سلّمها» and «اطلب مساعدة». The admin picks anyone (setAssignees). A
  servant on the job adds people (= helper); unticking themself as well
  hands it over (handOver). Server rules unchanged.
- Checklist lines given to other servants stay (they hold data).

Order: 1 → 2 → 3 → 4. Each with tests and a dev-browser check; nothing
committed without the user's say.
