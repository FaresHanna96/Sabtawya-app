-- Event hub, part 5: the last day to pay for an activity (optional). The
-- overview and the payments tab show it, and the day-before reminder (part 6)
-- tells the admins how many have not paid yet.
alter table public.events
  add column if not exists payment_deadline date;
