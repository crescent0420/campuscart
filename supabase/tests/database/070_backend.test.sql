begin;
select plan(29);
create temp table t as select tests.new_member('Aline Uwase') as seller, tests.new_member('Eric 100%') as buyer,
  tests.new_admin('Admin') as admin;
alter table t add item uuid;
grant select, update on t to anon, authenticated;
update t set item = tests.new_listing(seller);
create function pg_temp.put(bucket text, path text) returns void language sql as $$
  insert into storage.objects (bucket_id, name) values (bucket, path) $$;
grant execute on function pg_temp.put(text, text) to anon, authenticated;

-- Photo storage
select is((select count(*)::int from storage.buckets where id in ('listing-photos', 'profile-photos') and public
  and file_size_limit <= 5242880 and allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']), 2, 'both buckets limit size and type');
select tests.act_as_visitor();
select throws_ok($$select pg_temp.put('listing-photos', (select seller from t) || '/v.jpg')$$, '42501', null, 'visitors cannot upload');
select tests.act_as((select buyer from t));
select throws_ok($$select pg_temp.put('listing-photos', (select seller from t) || '/v.jpg')$$, '42501', null, 'nor members into another folder');
select throws_ok($$select pg_temp.put('listing-photos', auth.uid() || '/page.html')$$, '42501', null, 'only photo file names');
select throws_ok($$select pg_temp.put('listing-photos', auth.uid() || '/a/b.jpg')$$, '42501', null, 'no folders inside');
select lives_ok($$select pg_temp.put('listing-photos', auth.uid() || '/n' || n || '.jpg') from generate_series(1, 10) n$$, 'ten unused photos are allowed');
select throws_ok($$select pg_temp.put('listing-photos', auth.uid() || '/n11.jpg')$$, '42501', null, 'the eleventh is refused');
select lives_ok($$select pg_temp.put('profile-photos', auth.uid() || '/me.jpg')$$, 'the profile bucket counts on its own');
select is((select count(*)::int from storage.objects), 11, 'members list only their own files');

-- Suspended members
reset role;
update public.profiles set suspended_at = now() where id = (select seller from t);
select tests.act_as((select seller from t));
select throws_ok($$select pg_temp.put('listing-photos', auth.uid() || '/s.jpg')$$, '42501', null, 'B15: suspended members cannot upload');
reset role;
update public.profiles set suspended_at = null where id = (select seller from t);

-- Which files a member may delete (the storage service asks the same rule)
select is(private.photo_in_use('listing-photos', (select path from public.listing_photos where listing_id = (select item from t))), true, 'a photo on a listing is in use');
select is(private.photo_in_use('listing-photos', 'x/y.jpg'), false, 'an unused one is not');

-- B1, asked before the account is made
select is(private.before_user_created('{"user":{"email":"a@ur.ac.rw"}}'), '{}', 'B1: the sign-up check lets university addresses in');
select is(private.before_user_created('{"user":{"email":"a@gmail.com"}}') -> 'error' ->> 'message', 'EMAIL_NOT_ALLOWED', 'B1: and refuses others');
select is(private.before_user_created('{"user":{}}') -> 'error' ->> 'message', 'EMAIL_NOT_ALLOWED', 'B1: also when there is no address');
select ok(has_function_privilege('supabase_auth_admin', 'private.before_user_created(jsonb)', 'execute'), 'the sign-in service may run it');

-- Scheduled work and live chat
select is((select schedule from cron.job where jobname = 'campuscart-upkeep' and active), '*/5 * * * *', 'B7, B8, B10: the clean-up runs every 5 minutes');
select is((select string_agg(tablename, ',') from pg_publication_tables where pubname = 'supabase_realtime'), 'messages', 'only messages are sent live');

-- A2
select tests.act_as((select buyer from t));
select throws_ok('select * from public.admin_members()', 'P0001', 'ADMIN_ONLY', 'members cannot list members');
select throws_ok('select * from public.dashboard_figures()', 'P0001', 'ADMIN_ONLY', 'or see the figures');
select public.send_report('member', (select seller from t), 'rude');
select tests.act_as((select admin from t));
select is((select full_name || ' ' || open_reports from public.admin_members('uwase')), 'Aline Uwase 1', 'A2: an admin finds a member and sees open reports');
select is((select count(*)::int from public.admin_members('100%')), 1, 'signs in a search are ordinary text');
select is((select count(*)::int from public.admin_members(suspended_only => true)), 0, 'nobody is suspended yet');
select public.suspend_member((select seller from t), 'Rude messages');
select is((select full_name from public.admin_members('', true)), 'Aline Uwase', 'A2: suspended members can be listed');

-- A4
select is((select listings_on_sale from public.dashboard_figures()), 0::bigint, 'A4: listings of a suspended member do not count');
select public.restore_member((select seller from t), 'Said sorry');
select results_eq('select * from public.dashboard_figures()', 'values (3::bigint, 1::bigint, 0::bigint, 1::bigint)', 'A4: members, items on sale, sales, open reports');
select tests.act_as((select buyer from t));
select public.make_offer((select item from t), 5000);
select tests.act_as((select seller from t));
select lives_ok($$select public.accept_offer((select id from public.offers where status = 'open'))$$, 'a sale starts');
select tests.act_as((select buyer from t));
select lives_ok($$select public.confirm_received((select id from public.sales))$$, 'and completes');
select tests.act_as((select admin from t));
select results_eq('select listings_on_sale, sales_completed from public.dashboard_figures()', 'values (0::bigint, 1::bigint)', 'A4: the figures follow');
select * from finish();
rollback;
