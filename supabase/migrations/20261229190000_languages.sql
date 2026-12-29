-- Emails in the language a member uses the app in (U3, B18).
-- The app saves it. Others cannot see it, like wants_updates.

alter table public.profiles add column language text not null default 'en' check (language in ('en', 'fr', 'rw'));
grant update (language) on public.profiles to authenticated;

drop function public.my_account();
create function public.my_account()
returns table (id uuid, full_name text, role text, suspended_at timestamptz, wants_updates boolean, language text)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.full_name, p.role, p.suspended_at, p.wants_updates, p.language
  from public.profiles p where p.id = (select auth.uid());
$$;

-- The same as before, and it also hands out the language.
drop function public.take_emails();
create function public.take_emails()
returns table (id uuid, address text, member_name text, other_name text, title text,
               amount_rwf integer, price_rwf integer, listing_id uuid, conversation_id uuid,
               language text)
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
           o.amount_rwf, l.price_rwf, l.id, c.id, me.language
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

-- Making a function again closes it again.
revoke execute on function public.my_account(), public.take_emails() from public, anon, authenticated;
grant execute on function public.my_account() to authenticated;
grant execute on function public.take_emails() to service_role;
