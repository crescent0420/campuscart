begin;
select plan(18);

-- B1
select ok(private.email_allowed(e), e || ' may join')
from unnest(array['a@ur.ac.rw', 'a@stud.ur.ac.rw', 'A@UR.AC.RW']) e;
select ok(not private.email_allowed(e), coalesce(e, 'no address') || ' may not join')
from unnest(array['a@gmail.com', 'a@fakeur.ac.rw', 'a@ur.ac.rw.example.com', 'a@b@ur.ac.rw', null]) e;
select throws_ok($$select tests.new_member('Outsider', 'someone@example.com')$$,
  'P0001', 'EMAIL_NOT_ALLOWED', 'B1: the database refuses other addresses');
insert into private.allowed_emails values ('demo@example.com', 'test');
select lives_ok($$select tests.new_member('Demo buyer', 'demo@example.com')$$, 'B1: allowed demo address joins');

-- A profile only after the code is entered
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000001', 'new@ur.ac.rw', '{"full_name":"Aline U","role":"admin"}');
select is((select count(*)::int from public.profiles where id = '00000000-0000-0000-0000-000000000001'), 0,
  'B1: no profile before the email is confirmed');
update auth.users set email_confirmed_at = now() where id = '00000000-0000-0000-0000-000000000001';
select is((select full_name from public.profiles where id = '00000000-0000-0000-0000-000000000001'), 'Aline U',
  'B1: profile appears after the email is confirmed');
select is((select role from public.profiles where id = '00000000-0000-0000-0000-000000000001'), 'member',
  'B2: asking to be admin at sign-up does nothing');
select throws_ok($$update auth.users set email = 'x@gmail.com' where id = '00000000-0000-0000-0000-000000000001'$$,
  'P0001', 'EMAIL_NOT_ALLOWED', 'B1: an account cannot move to another address later');
select tests.new_member(' ', 'blank@ur.ac.rw');
select is((select p.full_name from public.profiles p join auth.users u on u.id = p.id where u.email = 'blank@ur.ac.rw'), 'New member',
  'an empty name becomes "New member"');

-- Own profile
select tests.act_as('00000000-0000-0000-0000-000000000001');
select lives_ok($$update public.profiles set full_name = 'Aline Uwase' where id = auth.uid()$$, 'members edit their own name');
select throws_ok($$update public.profiles set role = 'admin' where id = auth.uid()$$, '42501', null,
  'B2: members cannot make themselves admin');
select throws_ok($$update public.profiles set rating_sum = 50, rating_count = 10 where id = auth.uid()$$, '42501', null,
  'B12: members cannot change their own rating');
select * from finish();
rollback;
