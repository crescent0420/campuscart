-- Shared helpers for the tests. This file runs first and stays in the local
-- test database only; it is never part of a migration.
create extension if not exists pgtap with schema extensions;
drop schema if exists tests cascade;
create schema tests;
grant usage on schema tests to anon, authenticated;

-- Signs up a member the way Supabase does: a row in auth.users with a
-- confirmed email. No password is needed, because nobody signs in here.
create function tests.new_member(name text, email text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  new_id uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, email, email_confirmed_at, raw_user_meta_data)
  values (new_id, 'authenticated', 'authenticated',
          coalesce(email, 'm' || replace(new_id::text, '-', '') || '@stud.ur.ac.rw'),
          now(), jsonb_build_object('full_name', name));
  return new_id;
end; $$;

create function tests.new_admin(name text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  new_id uuid := tests.new_member(name);
begin
  update public.profiles set role = 'admin' where id = new_id;
  return new_id;
end; $$;

-- From here on, act like the app does for this member or for a visitor.
create function tests.act_as(member uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', member, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end; $$;

create function tests.act_as_visitor() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  perform set_config('role', 'anon', true);
end; $$;

-- Pretends that this member uploaded a photo and returns its path.
create function tests.upload(owner uuid, file text default replace(gen_random_uuid()::text, '-', ''),
                             bucket text default 'listing-photos')
returns text language sql security definer set search_path = '' as $$
  insert into storage.objects (bucket_id, name, owner_id)
  values (bucket, owner::text || '/' || file || '.jpg', owner::text) returning name;
$$;

-- Puts an item on sale for a member, with one photo, through the real action.
create function tests.new_listing(seller uuid, title text default 'Calculus textbook', price integer default 10000)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  before text := current_setting('request.jwt.claims', true);
  new_id uuid;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', seller)::text, true);
  new_id := public.create_listing(
    title, 'Used for one year, all pages present.',
    (select id from public.categories where slug = 'books'), 'good', price,
    (select id from public.campuses where name = 'Huye'), 'Main library',
    array[tests.upload(seller)]);
  perform set_config('request.jwt.claims', coalesce(before, ''), true);
  return new_id;
end; $$;

-- New functions are closed by default (see the permissions migration).
grant execute on all functions in schema tests to anon, authenticated;

select plan(1);
select has_function('tests', 'new_listing', 'the test helpers are ready');
select * from finish();
