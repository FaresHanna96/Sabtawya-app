-- admin_active_users (20261110005) listed people's names for the stats page.
-- Nothing calls it any more (the page and the app dropped it), so it goes.
drop function if exists public.admin_active_users(int);
