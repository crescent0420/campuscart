begin;
select plan(35);
create temp table t as select tests.new_member('Seller') as seller, tests.new_member('Buyer') as buyer,
  tests.new_member('Other') as other, tests.new_admin('Admin') as admin,
  (select id from public.categories where slug = 'books') as books,
  (select id from public.campuses where name = 'Huye') as huye;
alter table t add item uuid, add second uuid;
update t set item = tests.new_listing(seller);
grant select on t to anon, authenticated;
create function pg_temp.post(price int, photos text[], title text default 'Desk lamp') returns uuid language sql as $$
  select public.create_listing(title, 'Works well, warm light.', t.books, 'good', price, t.huye, 'Gate', photos) from t $$;
grant execute on function pg_temp.post(int, text[], text) to authenticated;
select tests.upload(t.seller, f) from t, unnest(array['a', 'b', 'q1', 'q2', 'q3', 'q4', 'q5']) f;

-- B3
select tests.act_as((select seller from t));
select throws_ok($$select pg_temp.post(99, array[(select seller from t) || '/a.jpg'])$$, '23514', null, 'B3: RWF 99 is too low');
select throws_ok($$select pg_temp.post(5000001, array[(select seller from t) || '/a.jpg'])$$, '23514', null, 'B3: RWF 5,000,001 is too high');
select lives_ok($$select pg_temp.post(100, array[(select seller from t) || '/a.jpg'])$$, 'B3: RWF 100 is allowed');
select lives_ok($$select pg_temp.post(5000000, array[(select seller from t) || '/b.jpg'])$$, 'B3: RWF 5,000,000 is allowed');
select throws_ok($$select pg_temp.post(500, '{}')$$, 'P0001', 'PHOTO_COUNT', 'B3: a photo is needed');
select throws_ok($$select pg_temp.post(500, null)$$, 'P0001', 'PHOTO_COUNT', 'B3: no photo list is refused');
select throws_ok($$select pg_temp.post(500, (select array_agg(seller || '/p' || n || '.jpg') from t, generate_series(1, 6) n))$$,
  'P0001', 'PHOTO_COUNT', 'B3: 6 photos are too many');
select lives_ok($$select pg_temp.post(500, (select array_agg(seller || '/q' || n || '.jpg') from t, generate_series(1, 5) n))$$,
  'B3: 5 photos are allowed');
select throws_ok($$select pg_temp.post(500, array[(select other from t) || '/a.jpg'])$$, 'P0001', 'PHOTO_NOT_YOURS',
  'photos of another member are refused');
select throws_ok($$select pg_temp.post(500, array[(select seller from t) || '/never.jpg'])$$, 'P0001', 'PHOTO_NOT_UPLOADED',
  'the photo must be uploaded first');
select throws_ok($$select pg_temp.post(500, array[(select seller from t) || '/../x/a.jpg'])$$, 'P0001', 'PHOTO_NOT_YOURS',
  'photo paths cannot leave the member''s folder');
select throws_ok($$select pg_temp.post(500, array[(select seller from t) || '/a.jpg'])$$, 'P0001', 'PHOTO_USED_TWICE',
  'one photo cannot serve two listings');
select throws_ok($$select pg_temp.post(500, array[(select seller from t) || '/z.jpg'], '  a  ')$$, '23514', null, 'B3: a real title is needed');
reset role;
select throws_ok($q$do $x$ begin
  insert into public.listings (seller_id, category_id, campus_id, title, description, condition, price_rwf, meeting_place)
  select seller, books, huye, 'No photo', 'Added without the action', 'good', 500, 'Gate' from t;
  set constraints all immediate;
end $x$ $q$, 'P0001', 'PHOTO_REQUIRED', 'B3: even direct inserts need a photo');
select throws_ok($$update public.listings set status = 'sold' where id = (select item from t)$$, 'P0001', 'STATUS_NOT_ALLOWED',
  'an item cannot jump from on sale to sold');

-- B4
select tests.act_as((select seller from t));
update public.listings set price_rwf = 12000 where id = (select item from t);
update public.listings set price_rwf = 8000 where id = (select item from t);
select tests.act_as_visitor();
select results_eq($$select old_price_rwf, new_price_rwf from public.price_changes where listing_id = (select item from t) order by new_price_rwf desc$$,
  $$values (10000, 12000), (12000, 8000)$$, 'B4: visitors see that the price went up and then down');

-- Who can change a listing
select tests.act_as((select other from t));
with x as (update public.listings set price_rwf = 100 where id = (select item from t) returning 1)
select is((select count(*)::int from x), 0, 'members cannot edit another member''s listing');
select throws_ok($$select public.hide_listing((select item from t))$$, 'P0001', 'LISTING_NOT_FOUND', 'or hide it');
select tests.act_as((select admin from t));
with x as (update public.listings set price_rwf = 100 where id = (select item from t) returning 1)
select is((select count(*)::int from x), 0, 'admins cannot rewrite a listing either');
select tests.act_as((select seller from t));
select throws_ok($$update public.listings set status = 'sold' where id = (select item from t)$$, '42501', null, 'sellers cannot set the status by hand');
select throws_ok($$update public.listings set expires_at = now() + interval '9 years' where id = (select item from t)$$, '42501', null, 'or the end date');
select throws_ok($$insert into public.listings (title) values ('x')$$, '42501', null, 'or add a listing around the action');
select throws_ok($$delete from public.listings where id = (select item from t)$$, '42501', null, 'or delete one');

-- B5
select lives_ok($$update public.listings set title = 'Calculus book' where id = (select item from t)$$, 'B5: the title can change before any offer');
select tests.act_as((select buyer from t));
select public.make_offer((select item from t), 9000);
select tests.act_as((select seller from t));
select throws_ok($$update public.listings set title = 'Bicycle' where id = (select item from t)$$, 'P0001', 'LISTING_HAS_OFFERS', 'B5: title locked after an offer');
select throws_ok($$update public.listings set condition = 'worn' where id = (select item from t)$$, 'P0001', 'LISTING_HAS_OFFERS', 'B5: condition locked after an offer');
select lives_ok($$update public.listings set price_rwf = 8500, description = 'Used for one year only.' where id = (select item from t)$$, 'B5: price and description still change');
select tests.act_as((select buyer from t));
select is((select amount_rwf from public.offers), 9000, 'B4: the open offer keeps its own amount');

-- B6
reset role;
select tests.new_listing((select other from t), 'Item ' || n) from generate_series(1, 20) n;
select throws_ok($$select tests.new_listing((select other from t))$$, 'P0001', 'TOO_MANY_LISTINGS', 'B6: listing 21 is refused');
update t set second = (select id from public.listings where title = 'Item 1' and seller_id = t.other);
select tests.act_as((select other from t));
select public.hide_listing((select second from t));
reset role;
select lives_ok($$select tests.new_listing((select other from t))$$, 'B6: hiding one makes room');
select tests.act_as((select other from t));
select throws_ok($$select public.relist_listing((select second from t))$$, 'P0001', 'TOO_MANY_LISTINGS', 'B6: relisting counts too');

-- B7
reset role;
select is((select round(extract(epoch from expires_at - created_at) / 86400)::int from public.listings where id = (select item from t)), 60, 'B7: a listing lasts 60 days');
update public.listings set expires_at = now() where id = (select item from t);
select tests.act_as_visitor();
select is((select count(*)::int from public.listings where id = (select item from t)), 0, 'B7: gone for visitors at once, before any clean-up');
reset role;
select private.run_upkeep();
select is((select l.status || '/' || o.status from public.listings l join public.offers o on o.listing_id = l.id where l.id = (select item from t)),
  'expired/expired', 'B7: clean-up expires the listing and its offers');
select tests.act_as((select seller from t));
select public.relist_listing((select item from t));
select ok((select status = 'on_sale' and expires_at > now() + interval '59 days' from public.listings where id = (select item from t)), 'B7: one action renews it for 60 days');
select * from finish();
rollback;
