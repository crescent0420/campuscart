begin;
select plan(23);
create temp table t as select tests.new_member('Seller') as seller, tests.new_member('Buyer') as buyer,
  tests.new_member('Other') as other, tests.new_admin('Admin') as admin;
alter table t add item uuid, add item2 uuid, add item3 uuid, add chat uuid;
update t set item = tests.new_listing(seller), item2 = tests.new_listing(seller, 'Desk chair'), item3 = tests.new_listing(seller, 'Bookshelf');
grant select, update on t to anon, authenticated;

select tests.act_as((select seller from t));
select throws_ok($$select public.open_conversation((select item from t))$$, 'P0001', 'OWN_LISTING', 'no chat with yourself');
select tests.act_as((select buyer from t));
select lives_ok($$update t set chat = public.open_conversation(item)$$, 'a buyer opens a chat');
select is(public.open_conversation((select item from t)), (select chat from t), 'opening again returns the same chat');
select lives_ok($$select public.send_message((select chat from t), 'Is it still there?')$$, 'a buyer writes');
select throws_ok($$select public.send_message((select chat from t), '   ')$$, 'P0001', 'MESSAGE_LENGTH', 'empty messages are refused');
select throws_ok($$select public.send_message((select chat from t), repeat('a', 2001))$$, 'P0001', 'MESSAGE_LENGTH', 'so are very long ones');
select throws_ok($$insert into public.messages (conversation_id, sender_id, body) select chat, seller, 'fake' from t$$, '42501', null, 'nobody writes in another name');
select tests.act_as((select seller from t));
select lives_ok($$select public.send_message((select chat from t), 'Yes')$$, 'the seller answers');
select is((select string_agg(body, ' / ' order by created_at) from public.messages), 'Is it still there? / Yes', 'both messages in order');
select tests.act_as((select other from t));
select is((select count(*)::int from public.messages) + (select count(*)::int from public.conversations), 0, 'others cannot read the chat');
select throws_ok($$select public.send_message((select chat from t), 'Hi')$$, 'P0001', 'CONVERSATION_NOT_FOUND', 'or write in it');
select tests.act_as((select admin from t));
select is((select count(*)::int from public.messages), 0, 'admins cannot read a chat nobody reported');
select tests.act_as((select buyer from t));
select public.send_report('conversation', (select chat from t), 'rude');
select tests.act_as((select admin from t));
select is((select count(*)::int from public.messages), 2, 'admins can read a reported chat');

-- A sale made without chatting first
select tests.act_as((select other from t));
create temp table deal as select public.make_offer((select item2 from t), 9000) as offer;
grant select on deal to authenticated;
select tests.act_as((select seller from t));
create temp table sold as select public.accept_offer((select offer from deal)) as sale;
grant select on sold to authenticated;
select lives_ok($$select public.send_message(public.open_sale_conversation((select sale from sold)), 'Where do we meet?')$$, 'the seller can open the chat of a sale');
select tests.act_as((select other from t));
select is((select body from public.messages), 'Where do we meet?', 'the buyer reads it');
select lives_ok($$select public.send_message(public.open_sale_conversation((select sale from sold)), 'At the gate')$$, 'and answers in the same chat');
select tests.act_as((select buyer from t));
select throws_ok($$select public.open_sale_conversation((select sale from sold))$$, 'P0001', 'SALE_NOT_FOUND', 'outsiders cannot open it');

-- B14, both directions
select tests.act_as((select seller from t));
insert into public.blocks (blocker_id, blocked_id) select seller, buyer from t;
select throws_ok($$select public.send_message((select chat from t), 'Hi')$$, 'P0001', 'MEMBER_BLOCKED', 'B14: the blocker cannot write');
select tests.act_as((select buyer from t));
select throws_ok($$select public.send_message((select chat from t), 'Hi')$$, 'P0001', 'MEMBER_BLOCKED', 'B14: the blocked member cannot write');
select throws_ok($$select public.open_conversation((select item3 from t))$$, 'P0001', 'MEMBER_BLOCKED', 'B14: or open a new chat');
select throws_ok($$select public.make_offer((select item from t), 9000)$$, 'P0001', 'MEMBER_BLOCKED', 'B14: or make an offer');
select is((select count(*)::int from public.blocks), 0, 'a member cannot see who blocked them');
select throws_ok($$insert into public.blocks (blocker_id, blocked_id) select seller, other from t$$, '42501', null, 'or block in another name');
select * from finish();
rollback;
