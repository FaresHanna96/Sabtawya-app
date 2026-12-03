-- Turns a signed-up account into Apple's reviewer account, with a test class
-- of made-up children. First sign up in the app with the demo email, then put
-- that email below and run this once in the Supabase SQL editor.
do $$
declare
  v_email text := 'PUT-DEMO-EMAIL-HERE';
  v_user  uuid;
  v_class uuid;
begin
  select id into v_user from auth.users where lower(email) = lower(v_email);
  if v_user is null then
    raise exception 'sign up with % first', v_email;
  end if;
  if exists (select 1 from public.profiles where id = v_user and role::text = 'admin') then
    raise exception 'never an admin account';
  end if;

  insert into public.app_review_accounts (user_id) values (v_user)
  on conflict do nothing;
  update public.profiles
     set is_active = true, role = 'servant', is_hidden = true, permissions = '{}'
   where id = v_user;
  delete from public.class_servants where servant_id = v_user;

  select id into v_class from public.classes where name = 'فصل تجريبي';
  if v_class is null then
    insert into public.classes (name) values ('فصل تجريبي') returning id into v_class;
    insert into public.children (class_id, full_name, gender)
    select v_class, 'طفل تجريبي ' || n, 'boy' from generate_series(1, 6) n;
  end if;
  insert into public.class_servants (class_id, servant_id) values (v_class, v_user);
end $$;
