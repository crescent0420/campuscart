-- CampusCart step 2, part 3: the actions members and admins can take.
-- Each action is one function, so all its changes are saved together or not
-- at all. They run with the owner's rights ("security definer"), which is why
-- each one checks who is calling before it does anything.
-- Actions that touch a sale lock its listing first, so two people cannot
-- change the same item at the same moment.

-- ---------------------------------------------------------------------------
-- Small checks used by the actions and by the permission rules
-- ---------------------------------------------------------------------------

create function private.is_active_member(member uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles p where p.id = member and p.suspended_at is null);
$$;

create function private.is_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'admin' and p.suspended_at is null
  );
$$;

-- B14: a block works in both directions.
create function private.is_blocked(one uuid, other uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.blocks b
    where (b.blocker_id = one and b.blocked_id = other)
       or (b.blocker_id = other and b.blocked_id = one)
  );
$$;

-- The signed-in member, or an error. B15: suspended members are stopped here.
create function private.require_member()
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if me is null or not exists (select 1 from public.profiles p where p.id = me) then
    perform private.fail('SIGN_IN_REQUIRED', 'Sign in first.');
  end if;
  if not private.is_active_member(me) then
    perform private.fail('MEMBER_SUSPENDED', 'Your account is suspended.');
  end if;
  return me;
end;
$$;

create function private.require_admin()
returns uuid
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_admin() then
    perform private.fail('ADMIN_ONLY', 'Only an admin can do this.');
  end if;
  return auth.uid();
end;
$$;

-- B6: at most 20 listings on sale. Reserved ones count too, because a
-- cancelled deal puts them back on sale. The lock stops two requests sent at
-- the same moment from both passing the check.
create function private.check_listing_limit(seller uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(hashtextextended('listing-limit:' || seller::text, 0));
  if (select count(*) from public.listings l
      where l.seller_id = seller and l.status in ('on_sale', 'reserved')) >= 20
  then
    perform private.fail('TOO_MANY_LISTINGS', 'You can have 20 listings on sale at most.');
  end if;
end;
$$;

create function private.save_photos(listing uuid, owner uuid, paths text[])
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if coalesce(cardinality(paths), 0) not between 1 and 5 then
    perform private.fail('PHOTO_COUNT', 'Add 1 to 5 photos.');
  end if;
  -- Each member uploads into a folder named after their own id.
  if exists (
    select 1 from unnest(paths) as p(path)
    where p.path is null or p.path !~ ('^' || owner::text || '/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$')
  ) then
    perform private.fail('PHOTO_NOT_YOURS', 'Use photos you uploaded yourself.');
  end if;
  delete from public.listing_photos where listing_id = listing;
  insert into public.listing_photos (listing_id, path, position)
  select listing, p.path, p.position from unnest(paths) with ordinality as p(path, position);
exception when unique_violation then
  perform private.fail('PHOTO_USED_TWICE', 'Each photo can be used once.');
end;
$$;

create function private.finish_sale(target uuid, received timestamptz)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  item uuid;
begin
  update public.sales
  set status = 'completed', received_at = received, completed_at = now()
  where id = target
  returning listing_id into item;
  update public.listings set status = 'sold' where id = item;
end;
$$;

-- After a cancelled deal the item goes back on sale, for at least a week.
create function private.undo_sale(target uuid, who uuid, why text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  item uuid;
begin
  update public.sales
  set status = 'cancelled', cancelled_by = who, cancel_reason = why
  where id = target
  returning listing_id into item;
  update public.listings
  set status = 'on_sale', expires_at = greatest(expires_at, now() + interval '7 days')
  where id = item;
end;
$$;

-- ---------------------------------------------------------------------------
-- Selling
-- ---------------------------------------------------------------------------

create function public.create_listing(
  title text, description text, category_id uuid, condition text, price_rwf integer,
  campus_id uuid, meeting_place text, photo_paths text[], faults text default ''
)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  new_id uuid;
begin
  perform private.check_listing_limit(me);
  insert into public.listings
    (seller_id, title, description, category_id, condition, price_rwf, campus_id, meeting_place, faults)
  values
    (me, btrim(create_listing.title), btrim(create_listing.description), create_listing.category_id,
     create_listing.condition, create_listing.price_rwf, create_listing.campus_id,
     btrim(create_listing.meeting_place), btrim(coalesce(create_listing.faults, '')))
  returning id into new_id;
  perform private.save_photos(new_id, me, photo_paths);
  return new_id;
end;
$$;

create function private.lock_my_listing(target uuid, me uuid)
returns public.listings
language plpgsql security definer set search_path = ''
as $$
declare
  item public.listings;
begin
  select * into item from public.listings l where l.id = target and l.seller_id = me for update;
  if not found then
    perform private.fail('LISTING_NOT_FOUND', 'This listing is not yours or does not exist.');
  end if;
  return item;
end;
$$;

create function public.set_listing_photos(listing_id uuid, photo_paths text[])
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  item public.listings := private.lock_my_listing(listing_id, me);
begin
  if item.status in ('reserved', 'sold', 'removed') then
    perform private.fail('LISTING_LOCKED', 'This listing can no longer be edited.');
  end if;
  perform private.save_photos(item.id, me, photo_paths);
end;
$$;

create function public.hide_listing(listing_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  item public.listings := private.lock_my_listing(listing_id, me);
begin
  update public.listings l set status = 'hidden' where l.id = item.id;
  update public.offers o set status = 'declined' where o.listing_id = item.id and o.status = 'open';
end;
$$;

-- Shows a hidden listing again, or renews an expired one (B7).
create function public.relist_listing(listing_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  item public.listings;
begin
  perform private.check_listing_limit(me);
  item := private.lock_my_listing(relist_listing.listing_id, me);
  if item.status not in ('hidden', 'expired') then
    perform private.fail('STATUS_NOT_ALLOWED', 'Only a hidden or expired listing can go back on sale.');
  end if;
  update public.listings l
  set status = 'on_sale',
      expires_at = case when l.status = 'hidden' and l.expires_at > now()
                        then l.expires_at else now() + interval '60 days' end
  where l.id = item.id;
end;
$$;

-- ---------------------------------------------------------------------------
-- Offers
-- ---------------------------------------------------------------------------

create function public.make_offer(listing_id uuid, amount_rwf integer)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  item public.listings;
  new_id uuid;
begin
  select * into item from public.listings l where l.id = make_offer.listing_id for update;
  if not found or item.status <> 'on_sale' or item.expires_at <= now()
     or not private.is_active_member(item.seller_id)
  then
    perform private.fail('LISTING_NOT_ON_SALE', 'This item is not on sale.');
  end if;
  if item.seller_id = me then
    perform private.fail('OWN_LISTING', 'You cannot make an offer on your own listing.');
  end if;
  if private.is_blocked(me, item.seller_id) then
    perform private.fail('MEMBER_BLOCKED', 'You cannot make an offer to this member.');
  end if;
  if make_offer.amount_rwf is null or make_offer.amount_rwf not between 100 and 5000000 then
    perform private.fail('AMOUNT_NOT_ALLOWED', 'Offer between RWF 100 and RWF 5,000,000.');
  end if;

  update public.offers o set status = 'expired'
  where o.listing_id = item.id and o.buyer_id = me and o.status = 'open' and o.expires_at <= now();

  insert into public.offers (listing_id, buyer_id, amount_rwf)
  values (item.id, me, make_offer.amount_rwf)
  returning id into new_id;
  return new_id;
exception when unique_violation then
  perform private.fail('OFFER_ALREADY_OPEN', 'Withdraw your open offer before you make a new one.');
  return null;
end;
$$;

create function public.withdraw_offer(offer_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
begin
  update public.offers o set status = 'withdrawn'
  where o.id = withdraw_offer.offer_id and o.buyer_id = me and o.status = 'open';
  if not found then
    perform private.fail('OFFER_NOT_OPEN', 'This offer is no longer open.');
  end if;
end;
$$;

create function public.decline_offer(offer_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
begin
  update public.offers o set status = 'declined'
  where o.id = decline_offer.offer_id and o.status = 'open'
    and exists (select 1 from public.listings l where l.id = o.listing_id and l.seller_id = me);
  if not found then
    perform private.fail('OFFER_NOT_OPEN', 'This offer is no longer open.');
  end if;
end;
$$;

-- B9: reserves the item, fixes the price and declines the other offers.
create function public.accept_offer(offer_id uuid)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  item public.listings;
  chosen public.offers;
  new_id uuid;
begin
  select l.* into item
  from public.listings l
  where l.id = (select o.listing_id from public.offers o where o.id = accept_offer.offer_id)
    and l.seller_id = me
  for update;
  if not found then
    perform private.fail('OFFER_NOT_FOUND', 'This offer is not on one of your listings.');
  end if;
  if item.status <> 'on_sale' or item.expires_at <= now() then
    perform private.fail('LISTING_NOT_ON_SALE', 'This item is not on sale.');
  end if;

  select * into chosen from public.offers o where o.id = accept_offer.offer_id for update;
  if chosen.status <> 'open' or chosen.expires_at <= now() then
    perform private.fail('OFFER_NOT_OPEN', 'This offer is no longer open.');
  end if;
  if not private.is_active_member(chosen.buyer_id) or private.is_blocked(me, chosen.buyer_id) then
    perform private.fail('MEMBER_BLOCKED', 'You cannot sell to this member.');
  end if;

  update public.offers o set status = 'accepted' where o.id = chosen.id;
  update public.offers o set status = 'declined'
  where o.listing_id = item.id and o.status = 'open';
  update public.listings l set status = 'reserved' where l.id = item.id;
  insert into public.sales (offer_id, listing_id, seller_id, buyer_id, price_rwf)
  values (chosen.id, item.id, me, chosen.buyer_id, chosen.amount_rwf)
  returning id into new_id;
  return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- Handing over, cancelling and rating
-- ---------------------------------------------------------------------------

create function private.lock_my_sale(target uuid, me uuid)
returns public.sales
language plpgsql security definer set search_path = ''
as $$
declare
  deal public.sales;
begin
  perform 1 from public.listings l
  where l.id = (select s.listing_id from public.sales s where s.id = target) for update;
  select * into deal from public.sales s
  where s.id = target and me in (s.seller_id, s.buyer_id) for update;
  if not found then
    perform private.fail('SALE_NOT_FOUND', 'This sale is not yours or does not exist.');
  end if;
  return deal;
end;
$$;

create function public.cancel_sale(sale_id uuid, reason text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  deal public.sales := private.lock_my_sale(sale_id, me);
begin
  if deal.status <> 'reserved' or deal.handed_over_at is not null then
    perform private.fail('SALE_CLOSED', 'This sale can no longer be cancelled.');
  end if;
  if char_length(btrim(coalesce(reason, ''))) not between 3 and 300 then
    perform private.fail('REASON_REQUIRED', 'Give a reason of 3 to 300 characters.');
  end if;
  perform private.undo_sale(deal.id, me, btrim(reason));
end;
$$;

create function public.mark_handed_over(sale_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  deal public.sales := private.lock_my_sale(sale_id, me);
begin
  if deal.seller_id <> me then
    perform private.fail('SELLER_ONLY', 'Only the seller can do this.');
  end if;
  if deal.status <> 'reserved' or deal.handed_over_at is not null then
    perform private.fail('SALE_CLOSED', 'This is already done.');
  end if;
  update public.sales s set handed_over_at = now() where s.id = deal.id;
end;
$$;

-- B10: the buyer's confirmation completes the sale.
create function public.confirm_received(sale_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  deal public.sales := private.lock_my_sale(sale_id, me);
begin
  if deal.buyer_id <> me then
    perform private.fail('BUYER_ONLY', 'Only the buyer can do this.');
  end if;
  if deal.status <> 'reserved' then
    perform private.fail('SALE_CLOSED', 'This sale is already finished or cancelled.');
  end if;
  perform private.finish_sale(deal.id, now());
end;
$$;

-- B11: once each, for a completed sale, within 14 days.
create function public.rate_sale(sale_id uuid, stars integer, comment text default '')
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  deal public.sales := private.lock_my_sale(sale_id, me);
  new_id uuid;
begin
  if deal.status <> 'completed' then
    perform private.fail('SALE_NOT_COMPLETED', 'You can rate after the sale is complete.');
  end if;
  if deal.completed_at <= now() - interval '14 days' then
    perform private.fail('RATING_TOO_LATE', 'Ratings close 14 days after the sale.');
  end if;
  insert into public.ratings (sale_id, rater_id, rated_id, stars, comment)
  values (deal.id, me, case when me = deal.seller_id then deal.buyer_id else deal.seller_id end,
          rate_sale.stars, btrim(coalesce(rate_sale.comment, '')))
  returning id into new_id;
  return new_id;
exception when unique_violation then
  perform private.fail('ALREADY_RATED', 'You have already rated this sale.');
  return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------

-- Opens the buyer's chat about a listing, or returns the one that exists.
create function public.open_conversation(listing_id uuid)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  item public.listings;
  chat uuid;
begin
  select c.id into chat from public.conversations c
  where c.listing_id = open_conversation.listing_id and c.buyer_id = me;
  if found then
    return chat;
  end if;

  select * into item from public.listings l where l.id = open_conversation.listing_id;
  if not found or item.status <> 'on_sale' or item.expires_at <= now()
     or not private.is_active_member(item.seller_id)
  then
    perform private.fail('LISTING_NOT_ON_SALE', 'This item is not on sale.');
  end if;
  if item.seller_id = me then
    perform private.fail('OWN_LISTING', 'This is your own listing.');
  end if;
  if private.is_blocked(me, item.seller_id) then
    perform private.fail('MEMBER_BLOCKED', 'You cannot write to this member.');
  end if;

  insert into public.conversations as c (listing_id, seller_id, buyer_id)
  values (item.id, item.seller_id, me)
  on conflict on constraint conversations_listing_id_buyer_id_key do update set updated_at = now()
  returning c.id into chat;
  return chat;
end;
$$;

create function public.send_message(conversation_id uuid, body text)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  chat public.conversations;
  new_id uuid;
begin
  select * into chat from public.conversations c
  where c.id = send_message.conversation_id and me in (c.seller_id, c.buyer_id) for update;
  if not found then
    perform private.fail('CONVERSATION_NOT_FOUND', 'This chat is not yours or does not exist.');
  end if;
  if private.is_blocked(chat.seller_id, chat.buyer_id)
     or not private.is_active_member(case when me = chat.seller_id then chat.buyer_id else chat.seller_id end)
  then
    perform private.fail('MEMBER_BLOCKED', 'You cannot write to this member.');
  end if;
  if char_length(btrim(coalesce(send_message.body, ''))) not between 1 and 2000 then
    perform private.fail('MESSAGE_LENGTH', 'Write 1 to 2,000 characters.');
  end if;

  insert into public.messages (conversation_id, sender_id, body)
  values (chat.id, me, btrim(send_message.body))
  returning id into new_id;
  update public.conversations c
  set last_message_at = clock_timestamp(),
      buyer_read_at = case when me = c.buyer_id then clock_timestamp() else c.buyer_read_at end,
      seller_read_at = case when me = c.seller_id then clock_timestamp() else c.seller_read_at end
  where c.id = chat.id;
  return new_id;
end;
$$;

create function public.mark_conversation_read(conversation_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  update public.conversations c
  set buyer_read_at = case when me = c.buyer_id then clock_timestamp() else c.buyer_read_at end,
      seller_read_at = case when me = c.seller_id then clock_timestamp() else c.seller_read_at end
  where c.id = mark_conversation_read.conversation_id and me in (c.seller_id, c.buyer_id);
  if not found then
    perform private.fail('CONVERSATION_NOT_FOUND', 'This chat is not yours or does not exist.');
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Reports
-- ---------------------------------------------------------------------------

create function public.send_report(about text, target_id uuid, reason text, details text default '')
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  known boolean;
  new_id uuid;
begin
  known := case about
    when 'listing' then exists (select 1 from public.listings l where l.id = target_id and l.seller_id <> me)
    when 'member' then target_id <> me and exists (select 1 from public.profiles p where p.id = target_id)
    when 'conversation' then exists (
      select 1 from public.conversations c where c.id = target_id and me in (c.seller_id, c.buyer_id))
    when 'sale' then exists (
      select 1 from public.sales s where s.id = target_id and me in (s.seller_id, s.buyer_id))
    else false
  end;
  if known is not true then
    perform private.fail('REPORT_TARGET', 'You cannot report this.');
  end if;
  if exists (
    select 1 from public.reports r
    where r.reporter_id = me and r.status = 'open'
      and target_id in (r.listing_id, r.member_id, r.conversation_id, r.sale_id)
  ) then
    perform private.fail('ALREADY_REPORTED', 'An admin is already looking at your report.');
  end if;

  insert into public.reports (reporter_id, listing_id, member_id, conversation_id, sale_id, reason, details)
  values (
    me,
    case when about = 'listing' then target_id end,
    case when about = 'member' then target_id end,
    case when about = 'conversation' then target_id end,
    case when about = 'sale' then target_id end,
    send_report.reason, btrim(coalesce(send_report.details, ''))
  )
  returning id into new_id;
  return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin work. Every action is written to admin_actions with its reason.
-- ---------------------------------------------------------------------------

create function private.require_reason(reason text)
returns text
language plpgsql set search_path = ''
as $$
begin
  if char_length(btrim(coalesce(reason, ''))) not between 3 and 300 then
    perform private.fail('REASON_REQUIRED', 'Give a reason of 3 to 300 characters.');
  end if;
  return btrim(reason);
end;
$$;

create function private.take_down(item uuid, who uuid, why text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.sales s set status = 'cancelled', cancelled_by = who, cancel_reason = why
  where s.listing_id = item and s.status = 'reserved';
  update public.offers o set status = 'declined' where o.listing_id = item and o.status = 'open';
  update public.listings l set status = 'removed' where l.id = item;
end;
$$;

create function public.remove_listing(listing_id uuid, reason text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_admin();
  why text := private.require_reason(reason);
  item public.listings;
begin
  select * into item from public.listings l where l.id = remove_listing.listing_id for update;
  if not found or item.status in ('sold', 'removed') then
    perform private.fail('STATUS_NOT_ALLOWED', 'This listing is sold, already removed or does not exist.');
  end if;
  perform private.take_down(item.id, me, why);
  insert into public.admin_actions (admin_id, action, listing_id, reason)
  values (me, 'remove_listing', item.id, why);
end;
$$;

-- B15. Listings are hidden by the permission rules while the member is
-- suspended, so they come back by themselves when the member is restored.
create function public.suspend_member(member_id uuid, reason text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_admin();
  why text := private.require_reason(reason);
  deal record;
begin
  update public.profiles p set suspended_at = now()
  where p.id = suspend_member.member_id and p.role = 'member' and p.suspended_at is null;
  if not found then
    perform private.fail('MEMBER_NOT_SUSPENDABLE', 'This is an admin, already suspended or does not exist.');
  end if;

  -- Free the other people in deals that have not been handed over yet.
  for deal in
    select s.id, s.listing_id from public.sales s
    where s.status = 'reserved' and s.handed_over_at is null
      and suspend_member.member_id in (s.seller_id, s.buyer_id)
    order by s.listing_id
  loop
    perform 1 from public.listings l where l.id = deal.listing_id for update;
    if exists (select 1 from public.sales s
               where s.id = deal.id and s.status = 'reserved' and s.handed_over_at is null)
    then
      perform private.undo_sale(deal.id, me, 'A member of this sale was suspended.');
    end if;
  end loop;
  update public.offers o set status = 'declined'
  where o.status = 'open'
    and (o.buyer_id = suspend_member.member_id
         or o.listing_id in (select l.id from public.listings l where l.seller_id = suspend_member.member_id));

  insert into public.admin_actions (admin_id, action, member_id, reason)
  values (me, 'suspend_member', suspend_member.member_id, why);
end;
$$;

create function public.restore_member(member_id uuid, reason text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_admin();
  why text := private.require_reason(reason);
begin
  update public.profiles p set suspended_at = null
  where p.id = restore_member.member_id and p.suspended_at is not null;
  if not found then
    perform private.fail('MEMBER_NOT_SUSPENDED', 'This member is not suspended.');
  end if;
  insert into public.admin_actions (admin_id, action, member_id, reason)
  values (me, 'restore_member', restore_member.member_id, why);
end;
$$;

-- Closing a report about an unfinished sale also settles it: upheld cancels
-- the sale and takes the listing down, dismissed lets the sale go on.
create function public.close_report(report_id uuid, upheld boolean, reason text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_admin();
  why text := private.require_reason(reason);
  closed public.reports;
  item uuid;
begin
  if upheld is null then
    perform private.fail('DECISION_REQUIRED', 'Say if the report is right or not.');
  end if;
  update public.reports r
  set status = case when upheld then 'upheld' else 'dismissed' end, closed_by = me, closed_at = now()
  where r.id = close_report.report_id and r.status = 'open'
  returning * into closed;
  if not found then
    perform private.fail('REPORT_CLOSED', 'This report is already closed or does not exist.');
  end if;

  if upheld and closed.sale_id is not null then
    select s.listing_id into item from public.sales s where s.id = closed.sale_id;
    perform 1 from public.listings l where l.id = item for update;
    if exists (select 1 from public.sales s where s.id = closed.sale_id and s.status = 'reserved') then
      perform private.take_down(item, me, why);
    end if;
  end if;

  insert into public.admin_actions (admin_id, action, report_id, reason)
  values (me, case when upheld then 'uphold_report' else 'dismiss_report' end, closed.id, why);
end;
$$;

-- ---------------------------------------------------------------------------
-- The signed-in member's own role and suspension, which others cannot see
-- ---------------------------------------------------------------------------

create function public.my_account()
returns table (id uuid, full_name text, role text, suspended_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.full_name, p.role, p.suspended_at
  from public.profiles p where p.id = (select auth.uid());
$$;

-- ---------------------------------------------------------------------------
-- Work done by the clock. Step 4 runs this every few minutes. A late run never
-- breaks a rule, because the actions above check the times themselves.
-- ---------------------------------------------------------------------------

create function private.run_upkeep()
returns table (listings_expired integer, offers_expired integer, sales_completed integer)
language plpgsql security definer set search_path = ''
as $$
declare
  deal record;
begin
  -- B7
  update public.listings l set status = 'expired' where l.status = 'on_sale' and l.expires_at <= now();
  get diagnostics listings_expired = row_count;

  -- B8
  update public.offers o set status = 'expired'
  where o.status = 'open'
    and (o.expires_at <= now()
         or exists (select 1 from public.listings l where l.id = o.listing_id and l.status = 'expired'));
  get diagnostics offers_expired = row_count;

  -- B10: 3 days after the handover, unless the buyer reported a problem.
  sales_completed := 0;
  for deal in
    select s.id, s.listing_id from public.sales s
    where s.status = 'reserved' and s.handed_over_at <= now() - interval '3 days'
    order by s.listing_id
  loop
    perform 1 from public.listings l where l.id = deal.listing_id for update;
    if exists (select 1 from public.sales s where s.id = deal.id and s.status = 'reserved')
       and not exists (
         select 1 from public.reports r join public.sales s on s.id = r.sale_id
         where s.id = deal.id and r.reporter_id = s.buyer_id and r.status <> 'dismissed')
    then
      perform private.finish_sale(deal.id, null);
      sales_completed := sales_completed + 1;
    end if;
  end loop;
  return next;
end;
$$;
