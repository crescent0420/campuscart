begin;
select plan(28);
create temp table t as select tests.new_member('Seller') as seller, tests.new_member('Buyer') as buyer,
  tests.new_member('Demo', 'demo-aline@example.com') as demo;
alter table t add item uuid, add demo_item uuid, add chat uuid, add offer uuid;
update t set item = tests.new_listing(seller, 'Desk lamp', 5000), demo_item = tests.new_listing(demo);
grant select, update on t to authenticated;

-- Pretends that all waiting emails became due, and that nothing is being sent.
create function pg_temp.time_passes() returns void language sql as
  $$update private.emails set send_after = now() - interval '1 second', taken_at = null where sent_at is null$$;
-- Hands out what is due and marks it as sent, like the sending function does.
create function pg_temp.send() returns bigint language plpgsql as $$
declare
  sent bigint;
begin
  create temp table batch on commit drop as select * from public.take_emails();
  perform public.email_sent(b.id) from batch b;
  select count(*) into sent from batch;
  drop table batch;
  return sent;
end; $$;

-- Offers
select tests.act_as((select buyer from t));
update t set offer = public.make_offer(item, 4500);
reset role;
select results_eq($$select e.address, e.member_name, e.other_name, e.title, e.amount_rwf, e.price_rwf, e.listing_id = t.item, e.conversation_id is null
    from public.take_emails() e, t$$,
  $$select u.email::text, 'Seller', 'Buyer', 'Desk lamp', 4500, 5000, true, true from auth.users u, t where u.id = t.seller$$,
  'B18: a new offer is emailed to the seller at once');
select is_empty('select * from public.take_emails()', 'B18: the same email is not handed out twice');
select pg_temp.time_passes();
select is(pg_temp.send(), 1::bigint, 'B18: an email that failed is tried again later');
select pg_temp.time_passes();
select is(pg_temp.send(), 0::bigint, 'B18: a sent email is finished');

select tests.act_as((select buyer from t));
select public.withdraw_offer((select offer from t));
update t set offer = public.make_offer(item, 4600);
reset role;
select is(pg_temp.send(), 0::bigint, 'B18: offering again and again does not fill the inbox');
select is((select count(*)::int from private.emails where sent_at is null and send_after > now() + interval '50 minutes'), 1,
  'B18: the next one waits an hour');
select tests.act_as((select buyer from t));
select public.withdraw_offer((select offer from t));
reset role;
select pg_temp.time_passes();
select is(pg_temp.send(), 0::bigint, 'B18: a withdrawn offer is not emailed');

-- Messages
select tests.act_as((select buyer from t));
update t set chat = public.open_conversation(item);
select public.send_message((select chat from t), 'Hello');
select public.send_message((select chat from t), 'Is it still there?');
reset role;
select is(pg_temp.send(), 0::bigint, 'B18: a message is not emailed at once');
select is((select count(*)::int from private.emails where conversation_id is not null), 1, 'B18: two messages give one email');
select pg_temp.time_passes();
select results_eq('select member_name, other_name, title, amount_rwf from public.take_emails()',
  $$values ('Seller', 'Buyer', 'Desk lamp', null::integer)$$, 'B18: an unread message is emailed to the other person');
select pg_temp.time_passes();
select is(pg_temp.send(), 1::bigint, 'and marked as sent');
select tests.act_as((select buyer from t));
select public.send_message((select chat from t), 'Hello?');
reset role;
select is((select count(*)::int from private.emails where conversation_id is not null and sent_at is null), 0,
  'B18: no second email before the chat is opened');

select tests.act_as((select seller from t));
select public.mark_conversation_read((select chat from t));
select tests.act_as((select buyer from t));
select public.send_message((select chat from t), 'Thanks');
reset role;
select is((select count(*)::int from private.emails where conversation_id is not null and sent_at is null), 1,
  'B18: after opening the chat, a new message counts again');
select tests.act_as((select seller from t));
select public.mark_conversation_read((select chat from t));
reset role;
select pg_temp.time_passes();
select is(pg_temp.send(), 0::bigint, 'B18: a message read in time is not emailed');

-- Who gets none
select tests.act_as((select seller from t));
select lives_ok($$update public.profiles set wants_updates = false where id = (select seller from t)$$, 'U2, B18: members turn the emails off');
select is((select wants_updates from public.my_account()), false, 'U2: and see their choice');
select lives_ok($$update public.profiles set language = 'rw' where id = (select seller from t)$$, 'U3, B18: the app saves the language of the emails');
select is((select language from public.my_account()), 'rw', 'U3: and reads it back');
select throws_ok($$update public.profiles set language = 'xx' where id = (select seller from t)$$, '23514', null, 'U3: only the three languages');
select throws_ok('select wants_updates from public.profiles', '42501', null, 'nobody else sees it');
select tests.act_as((select buyer from t));
update t set offer = public.make_offer(item, 4700);
select public.make_offer((select demo_item from t), 5000);
reset role;
select pg_temp.time_passes();
select is(pg_temp.send(), 0::bigint, 'B18: no email when they are off, and none to a demo seller');

-- After 3 failures, and when the day is full
update public.profiles set wants_updates = true where id = (select seller from t);
insert into private.emails (member_id, offer_id, send_after, tries) select seller, offer, now(), 3 from t;
select is(pg_temp.send(), 0::bigint, 'B18: 3 tries at most');
update private.emails set tries = 0 where sent_at is null;
insert into private.emails (member_id, offer_id, send_after, sent_at) select seller, offer, now(), now() from t, generate_series(1, 300);
select is(pg_temp.send(), 0::bigint, 'B18: 300 emails a day at most');

-- The clock
select lives_ok('select private.wake_email_sender()', 'without an address, the clock does nothing');
select is((select count(*)::int from net.http_request_queue), 0, 'and calls nobody');
insert into private.email_sender (address) values ('http://127.0.0.1:9/send-emails');
select private.wake_email_sender();
select is((select count(*)::int from net.http_request_queue where url like '%/send-emails'), 1, 'with an address, it wakes the function');

select tests.act_as((select buyer from t));
select throws_ok('select * from public.take_emails()', '42501', null, 'B13: members cannot read the waiting emails');
select throws_ok('select public.email_sent(gen_random_uuid())', '42501', null, 'or mark them');
select * from finish();
rollback;
