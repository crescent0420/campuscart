-- Emails about new offers and unread messages (B18).
-- The database decides who gets an email and when. The function in
-- supabase/functions/send-emails only writes and sends it.

create extension if not exists pg_net with schema extensions;

-- ---------------------------------------------------------------------------
-- Members can turn these emails off. Others cannot see the choice, so it is
-- read through my_account and not granted on the table.
-- ---------------------------------------------------------------------------

alter table public.profiles add column wants_updates boolean not null default true;
grant update (wants_updates) on public.profiles to authenticated;

drop function public.my_account();
create function public.my_account()
returns table (id uuid, full_name text, role text, suspended_at timestamptz, wants_updates boolean)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.full_name, p.role, p.suspended_at, p.wants_updates
  from public.profiles p where p.id = (select auth.uid());
$$;

-- ---------------------------------------------------------------------------
-- Emails that wait to be sent, and those sent in the last 30 days
-- ---------------------------------------------------------------------------

create table private.emails (
  id               uuid primary key default gen_random_uuid(),
  member_id        uuid not null references public.profiles (id) on delete cascade,
  offer_id         uuid references public.offers (id) on delete cascade,
  conversation_id  uuid references public.conversations (id) on delete cascade,
  send_after       timestamptz not null,
  tries            integer not null default 0,
  taken_at         timestamptz,
  sent_at          timestamptz,
  created_at       timestamptz not null default clock_timestamp(),
  check (num_nonnulls(offer_id, conversation_id) = 1)
);

create index emails_waiting_idx on private.emails (send_after) where sent_at is null;
create index emails_offer_idx on private.emails (offer_id);
create index emails_conversation_idx on private.emails (conversation_id, created_at);
create index emails_member_idx on private.emails (member_id);
alter table private.emails enable row level security;

-- A new offer: at once. When the same buyer withdraws and offers again, the
-- next email waits until an hour after the last one.
create function private.email_about_offer()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into private.emails (member_id, offer_id, send_after)
  select l.seller_id, new.id, greatest(now(), (
    select max(e.sent_at) + interval '1 hour'
    from private.emails e join public.offers o on o.id = e.offer_id
    where o.listing_id = new.listing_id and o.buyer_id = new.buyer_id))
  from public.listings l where l.id = new.listing_id;
  return null;
end;
$$;

create trigger email_about_offer after insert on public.offers
  for each row execute function private.email_about_offer();

-- A new message: after 5 minutes, and only if it is still unread then. There
-- is one email per chat until the member opens that chat again.
create function private.email_about_message()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  chat public.conversations;
  reader uuid;
  read_at timestamptz;
begin
  select * into chat from public.conversations c where c.id = new.conversation_id;
  reader := case when new.sender_id = chat.seller_id then chat.buyer_id else chat.seller_id end;
  read_at := case when reader = chat.seller_id then chat.seller_read_at else chat.buyer_read_at end;
  if not exists (
    select 1 from private.emails e
    where e.conversation_id = chat.id and e.member_id = reader
      and e.created_at > coalesce(read_at, '-infinity'))
  then
    insert into private.emails (member_id, conversation_id, send_after)
    values (reader, chat.id, now() + interval '5 minutes');
  end if;
  return null;
end;
$$;

create trigger email_about_message after insert on public.messages
  for each row execute function private.email_about_message();

-- ---------------------------------------------------------------------------
-- For the sending function only
-- ---------------------------------------------------------------------------

-- Hands out up to 10 emails that are due. An email that nobody needs any more
-- is dropped here: read, withdrawn, blocked, suspended or turned off.
-- example.com belongs to nobody, and the demo sellers use it.
create function public.take_emails()
returns table (id uuid, address text, member_name text, other_name text, title text,
               amount_rwf integer, price_rwf integer, listing_id uuid, conversation_id uuid)
language plpgsql security definer set search_path = ''
as $$
begin
  delete from private.emails e
  where e.sent_at is null and e.send_after <= now() and not (
    exists (
      select 1 from public.profiles p join auth.users u on u.id = p.id
      where p.id = e.member_id and p.wants_updates and p.suspended_at is null
        and u.email is not null and u.email not like '%@example.com')
    and (
      exists (
        select 1 from public.offers o
        where o.id = e.offer_id and o.status = 'open' and o.expires_at > now()
          and not private.is_blocked(o.buyer_id, e.member_id))
      or exists (
        select 1 from public.conversations c
        where c.id = e.conversation_id and not private.is_blocked(c.seller_id, c.buyer_id)
          and c.last_message_at > coalesce(
            case when e.member_id = c.seller_id then c.seller_read_at else c.buyer_read_at end, '-infinity'))));

  return query
    with due as (
      select e.id from private.emails e
      where e.sent_at is null and e.send_after <= now() and e.tries < 3
        and (e.taken_at is null or e.taken_at < now() - interval '10 minutes')
        -- Gmail allows 500 emails a day. The rest is for sign-up codes.
        and (select count(*) from private.emails s where s.sent_at > now() - interval '1 day') < 300
      order by e.send_after
      limit 10
      for update skip locked
    ), taken as (
      update private.emails e set taken_at = now(), tries = e.tries + 1
      from due where e.id = due.id
      returning e.*
    )
    select t.id, u.email::text, me.full_name, other.full_name, l.title,
           o.amount_rwf, l.price_rwf, l.id, c.id
    from taken t
    join auth.users u on u.id = t.member_id
    join public.profiles me on me.id = t.member_id
    left join public.offers o on o.id = t.offer_id
    left join public.conversations c on c.id = t.conversation_id
    join public.listings l on l.id = coalesce(o.listing_id, c.listing_id)
    join public.profiles other on other.id = coalesce(
      o.buyer_id, case when t.member_id = c.seller_id then c.buyer_id else c.seller_id end);
end;
$$;

create function public.email_sent(email_id uuid)
returns void
language sql security definer set search_path = ''
as $$
  update private.emails e set sent_at = now() where e.id = email_sent.email_id;
$$;

-- ---------------------------------------------------------------------------
-- Every minute: wake the sending function when something is due. Nothing
-- happens until its address is saved, so a local database sends nothing.
-- docs/deployment.md has the line that saves it.
-- ---------------------------------------------------------------------------

create table private.email_sender (
  only_one  boolean primary key default true check (only_one),
  address   text not null check (address ~ '^https?://')
);
alter table private.email_sender enable row level security;

create function private.wake_email_sender()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if exists (
    select 1 from private.emails e
    where e.sent_at is null and e.send_after <= now() and e.tries < 3
      and (e.taken_at is null or e.taken_at < now() - interval '10 minutes'))
  then
    perform net.http_post(url := s.address, body := '{}'::jsonb, timeout_milliseconds := 30000)
    from private.email_sender s;
  end if;
end;
$$;

select cron.schedule('campuscart-emails', '* * * * *', 'select private.wake_email_sender()');
select cron.schedule('campuscart-old-emails', '30 1 * * *',
  $$delete from private.emails where created_at < now() - interval '30 days'$$);

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on all functions in schema private from public;
revoke execute on function public.my_account(), public.take_emails(), public.email_sent(uuid)
  from public, anon, authenticated;
grant execute on function public.my_account() to authenticated;
grant execute on function public.take_emails(), public.email_sent(uuid) to service_role;
