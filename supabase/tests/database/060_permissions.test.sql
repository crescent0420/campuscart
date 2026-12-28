begin;
select plan(20);
create temp table t as select tests.new_member('Seller') as seller, tests.new_member('Buyer') as buyer, tests.new_admin('Admin') as admin;
alter table t add item uuid, add hidden uuid;
update t set item = tests.new_listing(seller), hidden = tests.new_listing(seller, 'Hidden item');
grant select on t to anon, authenticated;

-- Nothing is forgotten
select is((select count(*)::int from pg_tables where schemaname = 'public'), 15, 'there are 15 tables');
select is_empty($$select tablename from pg_tables where schemaname in ('public', 'private') and not rowsecurity$$, 'row level security is on everywhere');
select is_empty($$select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private') and not coalesce(p.proconfig @> array['search_path=""'], false)$$, 'every function has a fixed search path');
select is_empty($$select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute')$$,
  'visitors can run no action');
select is_empty($$select table_name, privilege_type from information_schema.role_table_grants
  where grantee = 'anon' and table_schema = 'public' and privilege_type <> 'SELECT'$$, 'visitors can change no table');
select is_empty($$select p.oid::regprocedure from pg_proc p where p.pronamespace = 'private'::regnamespace
  and p.proname not in ('is_admin', 'is_active_member', 'is_involved', 'sale_is_reported', 'conversation_is_reported',
    'photo_in_use', 'can_upload')
  and has_function_privilege('authenticated', p.oid, 'execute')$$, 'members can run only the seven yes/no helpers in private');
select is_empty($$select c.conrelid::regclass, a.attname from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
  where c.contype = 'f' and c.connamespace = 'public'::regnamespace and a.attname not in ('cancelled_by', 'closed_by')
  and c.conrelid <> 'public.admin_actions'::regclass
  and not exists (select 1 from pg_index i where i.indrelid = c.conrelid and i.indkey[0] = c.conkey[1])$$, 'columns that point to other tables are indexed');

-- Visitors
select tests.act_as((select seller from t));
select public.hide_listing((select hidden from t));
select tests.act_as_visitor();
select is((select count(*)::int from public.listings where seller_id = (select seller from t)), 1, 'visitors see items on sale, not hidden ones');
select is((select count(*)::int from public.listing_photos p where p.path like (select seller from t) || '/%'), 1, 'and only photos of those');
select is((select count(*)::int from public.categories), 5, 'visitors see the categories');
select is((select count(*)::int from public.campuses), 7, 'and the campuses');
select throws_ok('select * from public.' || x, '42501', null, 'visitors cannot read ' || x)
from unnest(array['offers', 'messages', 'reports']) x;
select throws_ok('select role from public.profiles', '42501', null, 'nobody sees who is an admin from the profiles');

-- Members and saved items
select tests.act_as((select buyer from t));
select throws_ok('select suspended_at from public.profiles', '42501', null, 'members cannot see who is suspended');
select lives_ok($$insert into public.saved_listings (member_id, listing_id) select buyer, item from t$$, 'members save an item');
select throws_ok($$insert into public.saved_listings (member_id, listing_id) select buyer, hidden from t$$, '42501', null, 'but not a hidden one');
select tests.act_as((select seller from t));
select is((select count(*)::int from public.saved_listings), 0, 'saved items are private');

-- Admins
select tests.act_as((select admin from t));
select lives_ok($$insert into public.categories (slug, name, position) values ('sports', 'Sports', 6)$$, 'admins add categories');
select * from finish();
rollback;
