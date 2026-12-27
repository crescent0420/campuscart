begin;
select plan(48);
create temp table t as select tests.new_member('Seller') as seller, tests.new_member('Buyer') as buyer,
  tests.new_member('Second buyer') as other, tests.new_admin('Admin') as admin;
alter table t add item uuid, add offer uuid, add offer2 uuid, add sale uuid;
update t set item = tests.new_listing(seller);
grant select, update on t to anon, authenticated;

-- B8
select tests.act_as((select seller from t));
select throws_ok($$select public.make_offer((select item from t), 9000)$$, 'P0001', 'OWN_LISTING', 'no offers on your own listing');
select tests.act_as((select buyer from t));
select throws_ok($$select public.make_offer((select item from t), 99)$$, 'P0001', 'AMOUNT_NOT_ALLOWED', 'B8: offers follow the price limits');
select lives_ok($$update t set offer = public.make_offer(item, 15000)$$, 'B8: an offer can be above the listed price');
select throws_ok($$select public.make_offer((select item from t), 9000)$$, 'P0001', 'OFFER_ALREADY_OPEN', 'B8: one open offer per listing');
select lives_ok($$select public.withdraw_offer((select offer from t))$$, 'a buyer can withdraw');
select lives_ok($$update t set offer = public.make_offer(item, 8000)$$, 'B8: and offer again, below the price');
select tests.act_as((select other from t));
select lives_ok($$update t set offer2 = public.make_offer(item, 9500)$$, 'another buyer can offer too');
select throws_ok($$select public.withdraw_offer((select offer from t))$$, 'P0001', 'OFFER_NOT_OPEN', 'nobody withdraws another buyer''s offer');
select throws_ok($$select public.accept_offer((select offer2 from t))$$, 'P0001', 'OFFER_NOT_FOUND', 'a buyer cannot accept their own offer');
select throws_ok($$select public.decline_offer((select offer from t))$$, 'P0001', 'OFFER_NOT_OPEN', 'or decline a rival''s');
reset role;
select is((select round(extract(epoch from expires_at - created_at) / 3600)::int from public.offers where id = (select offer from t)), 48, 'B8: an offer lasts 48 hours');
update public.offers set expires_at = now() where id = (select offer from t);
select tests.act_as((select seller from t));
select throws_ok($$select public.accept_offer((select offer from t))$$, 'P0001', 'OFFER_NOT_OPEN', 'B8: an old offer cannot be accepted, even before clean-up');
select tests.act_as((select buyer from t));
select lives_ok($$update t set offer = public.make_offer(item, 8200)$$, 'B8: a new offer replaces the expired one');

-- B9
select tests.act_as((select seller from t));
select lives_ok($$update t set sale = public.accept_offer(offer)$$, 'B9: the seller accepts the lower offer if they like');
select is((select status from public.listings where id = (select item from t)), 'reserved', 'B9: the item is reserved');
select is((select status from public.offers where id = (select offer2 from t)), 'declined', 'B9: the other offer is declined');
select is((select price_rwf from public.sales where id = (select sale from t)), 8200, 'B4: the accepted offer fixes the price');
select throws_ok($$select public.accept_offer((select offer2 from t))$$, 'P0001', 'LISTING_NOT_ON_SALE', 'B9: a second accept is refused');
select throws_ok($$update public.listings set price_rwf = 20000 where id = (select item from t)$$, 'P0001', 'LISTING_LOCKED', 'B4: the price cannot change once reserved');
select throws_ok($$select public.hide_listing((select item from t))$$, 'P0001', 'STATUS_NOT_ALLOWED', 'a reserved item cannot be hidden');
reset role;
select throws_ok($$insert into public.sales (offer_id, listing_id, seller_id, buyer_id, price_rwf) select offer2, item, seller, other, 9500 from t$$,
  '23505', null, 'B9: the table itself refuses a second sale');
select throws_ok($$update public.sales set price_rwf = 1000 where id = (select sale from t)$$, 'P0001', 'SALE_FIXED', 'the price of a sale is fixed');
select tests.act_as((select other from t));
select throws_ok($$select public.make_offer((select item from t), 9000)$$, 'P0001', 'LISTING_NOT_ON_SALE', 'no offers on a reserved item');
select is((select count(*)::int from public.sales), 0, 'outsiders cannot see the sale');
select throws_ok($$select public.confirm_received((select sale from t))$$, 'P0001', 'SALE_NOT_FOUND', 'or confirm it');

-- Cancelling
select tests.act_as((select buyer from t));
select throws_ok($$select public.cancel_sale((select sale from t), ' ')$$, 'P0001', 'REASON_REQUIRED', 'cancelling needs a reason');
select lives_ok($$select public.cancel_sale((select sale from t), 'I found another one')$$, 'the buyer can cancel before the handover');
select is((select status from public.listings where id = (select item from t)), 'on_sale', 'the item is back on sale');

-- B10
select lives_ok($$update t set offer = public.make_offer(item, 9000)$$, 'the buyer can offer again');
select tests.act_as((select seller from t));
update t set sale = public.accept_offer(offer);
select throws_ok($$select public.confirm_received((select sale from t))$$, 'P0001', 'BUYER_ONLY', 'B10: the seller cannot confirm for the buyer');
select tests.act_as((select buyer from t));
select throws_ok($$select public.mark_handed_over((select sale from t))$$, 'P0001', 'SELLER_ONLY', 'B10: the buyer cannot mark the handover');
select throws_ok($$select public.rate_sale((select sale from t), 5)$$, 'P0001', 'SALE_NOT_COMPLETED', 'B11: no rating before completion');
select tests.act_as((select seller from t));
select public.mark_handed_over((select sale from t));
select throws_ok($$select public.cancel_sale((select sale from t), 'Changed my mind')$$, 'P0001', 'SALE_CLOSED', 'no cancelling after the handover');
reset role;
select is((select sales_completed from private.run_upkeep()), 0, 'B10: nothing completes before 3 days');
update public.sales set handed_over_at = now() - interval '3 days' where id = (select sale from t);
select tests.act_as((select buyer from t));
select public.send_report('sale', (select sale from t), 'not_received', 'Nobody came');
reset role;
select is((select sales_completed from private.run_upkeep()), 0, 'B10: a reported problem stops the automatic completion');
select tests.act_as((select admin from t));
select public.close_report((select id from public.reports), false, 'Both confirmed the handover');
reset role;
select is((select sales_completed from private.run_upkeep()), 1, 'B10: completes after 3 days once the report is dismissed');
select is((select l.status || '/' || s.status from public.listings l join public.sales s on s.listing_id = l.id where s.id = (select sale from t)), 'sold/completed', 'the item is sold');

-- B11 and B12
select is((select sales_count from public.profiles where id = (select seller from t)), 1, 'B12: one sale counted, the cancelled one not');
select is((select rating_average from public.profiles where id = (select seller from t)), null, 'B12: no average before the first rating');
select tests.act_as((select other from t));
select throws_ok($$select public.rate_sale((select sale from t), 1)$$, 'P0001', 'SALE_NOT_FOUND', 'B11: outsiders cannot rate');
select tests.act_as((select buyer from t));
select throws_ok($$select public.rate_sale((select sale from t), 6)$$, '23514', null, 'B11: 5 stars at most');
select lives_ok($$select public.rate_sale((select sale from t), 4, 'Good book')$$, 'B11: the buyer rates');
select throws_ok($$select public.rate_sale((select sale from t), 5)$$, 'P0001', 'ALREADY_RATED', 'B11: once only');
select tests.act_as_visitor();
select is((select rating_average from public.profiles where id = (select seller from t)), 4.00, 'B12: visitors see the average');
reset role;
alter table public.sales disable trigger check_change;
update public.sales set completed_at = now() - interval '14 days' where id = (select sale from t);
alter table public.sales enable trigger check_change;
select tests.act_as((select seller from t));
select throws_ok($$select public.rate_sale((select sale from t), 5)$$, 'P0001', 'RATING_TOO_LATE', 'B11: ratings close after 14 days');

-- B16
reset role;
select throws_ok('delete from public.sales', 'P0001', 'HISTORY_KEPT', 'B16: sales are never deleted');
select throws_ok('delete from public.ratings', 'P0001', 'HISTORY_KEPT', 'B16: ratings are never deleted');
select throws_ok('update public.ratings set stars = 5', 'P0001', 'HISTORY_KEPT', 'B16: or changed');
select * from finish();
rollback;
