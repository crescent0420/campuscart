begin;
select plan(34);
create temp table t as select tests.new_member('Seller') as seller, tests.new_member('Buyer') as buyer,
  tests.new_admin('Admin') as admin, tests.new_admin('Second admin') as admin2;
alter table t add item uuid, add item2 uuid, add item3 uuid, add sale uuid, add sale3 uuid, add report uuid;
update t set item = tests.new_listing(seller), item2 = tests.new_listing(seller, 'Desk chair'), item3 = tests.new_listing(seller, 'Bookshelf');
grant select, update on t to anon, authenticated;

-- Members cannot do admin work
select tests.act_as((select buyer from t));
select throws_ok(q, 'P0001', 'ADMIN_ONLY', 'members cannot: ' || q) from unnest(array[
  'select public.remove_listing((select item from t), ''because'')',
  'select public.suspend_member((select seller from t), ''because'')',
  'select public.restore_member((select seller from t), ''because'')',
  'select public.close_report(gen_random_uuid(), true, ''because'')']) q;
select throws_ok($$insert into public.categories (slug, name) values ('x1', 'Mine')$$, '42501', null, 'members cannot add categories');

-- Reports
select throws_ok($$select public.send_report('member', auth.uid(), 'scam')$$, 'P0001', 'REPORT_TARGET', 'you cannot report yourself');
select throws_ok($$select public.send_report('sale', gen_random_uuid(), 'scam')$$, 'P0001', 'REPORT_TARGET', 'or a sale that is not yours');
select lives_ok($$update t set report = public.send_report('listing', item, 'fake_photo')$$, 'a member reports a listing');
select throws_ok($$select public.send_report('listing', (select item from t), 'scam')$$, 'P0001', 'ALREADY_REPORTED', 'once while it is open');
select tests.act_as((select seller from t));
select is((select count(*)::int from public.reports), 0, 'the seller does not see who reported');
select tests.act_as((select admin from t));
select lives_ok($$select public.close_report((select report from t), true, 'Photo from a shop site')$$, 'an admin closes the report');
select throws_ok($$select public.close_report((select report from t), true, 'Again')$$, 'P0001', 'REPORT_CLOSED', 'only once');

-- Removing a listing
select throws_ok($$select public.remove_listing((select item from t), '')$$, 'P0001', 'REASON_REQUIRED', 'a removal needs a reason');
select lives_ok($$select public.remove_listing((select item from t), 'Fake photo')$$, 'an admin removes the listing');
select tests.act_as((select seller from t));
select is((select status from public.listings where id = (select item from t)), 'removed', 'the seller still sees it as removed');
select throws_ok($$select public.relist_listing((select item from t))$$, 'P0001', 'STATUS_NOT_ALLOWED', 'and cannot bring it back');

-- An upheld report about a sale cancels it
reset role;
create function pg_temp.sell(item uuid) returns uuid language plpgsql as $$
declare o uuid; s uuid; begin
  perform tests.act_as((select buyer from t)); o := public.make_offer(item, 9000);
  perform tests.act_as((select seller from t)); s := public.accept_offer(o);
  reset role; return s; end $$;
update t set sale = pg_temp.sell(item2);
update t set sale3 = pg_temp.sell(item3);
select tests.act_as((select admin from t));
select is((select count(*)::int from public.sales), 0, 'admins do not see sales nobody reported');
select tests.act_as((select buyer from t));
update t set report = public.send_report('sale', sale, 'wrong_item');
select tests.act_as((select admin from t));
select is((select count(*)::int from public.sales), 1, 'admins see the reported sale');
select public.close_report((select report from t), true, 'A different chair');
select is((select l.status || '/' || s.status from public.sales s join public.listings l on l.id = s.listing_id where s.id = (select sale from t)),
  'removed/cancelled', 'upheld: sale cancelled and listing removed');

-- B15
select throws_ok($$select public.suspend_member((select admin2 from t), 'No')$$, 'P0001', 'REASON_REQUIRED', 'suspending needs a real reason');
select throws_ok($$select public.suspend_member((select admin2 from t), 'Not allowed')$$, 'P0001', 'MEMBER_NOT_SUSPENDABLE', 'admins cannot suspend admins');
select lives_ok($$select public.suspend_member((select seller from t), 'Two fake listings')$$, 'B15: an admin suspends a member');
select tests.act_as_visitor();
select is((select count(*)::int from public.listings where seller_id = (select seller from t)), 0, 'B15: their listings are hidden');
reset role;
select is((select status from public.sales where id = (select sale3 from t)), 'cancelled', 'B15: the buyer is freed from the open sale');
select tests.act_as((select seller from t));
select throws_ok($$select public.create_listing('Lamp', 'Works well, warm light.', gen_random_uuid(), 'good', 500, gen_random_uuid(), 'Gate', '{}')$$,
  'P0001', 'MEMBER_SUSPENDED', 'B15: a suspended member cannot post');
select throws_ok($$select public.make_offer((select item3 from t), 500)$$, 'P0001', 'MEMBER_SUSPENDED', 'B15: or offer');
select throws_ok($$select public.open_conversation((select item3 from t))$$, 'P0001', 'MEMBER_SUSPENDED', 'B15: or chat');
with x as (update public.listings set price_rwf = 700 where id = (select item3 from t) returning 1)
select is((select count(*)::int from x), 0, 'B15: or edit a listing');
select isnt((select suspended_at from public.my_account()), null, 'they can see that they are suspended');
select tests.act_as((select admin from t));
select lives_ok($$select public.restore_member((select seller from t), 'Talked with them')$$, 'an admin restores the member');
select tests.act_as_visitor();
select is((select count(*)::int from public.listings where id = (select item3 from t)), 1, 'their listing is back on sale');

-- B16 and the log
select tests.act_as((select admin2 from t));
select is((select count(*)::int from public.admin_actions), 5, 'every admin action is in the log');
reset role;
select throws_ok('delete from public.admin_actions', 'P0001', 'HISTORY_KEPT', 'B16: the log cannot be deleted');
select throws_ok($$update public.admin_actions set reason = 'other'$$, 'P0001', 'HISTORY_KEPT', 'B16: or rewritten');
select * from finish();
rollback;
