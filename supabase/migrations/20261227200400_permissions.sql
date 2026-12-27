-- CampusCart step 2, part 4: who can see and change what.
-- Two locks work together: GRANT says which columns and functions the app may
-- touch at all, and row level security (RLS) says which rows.
-- anon = a visitor, authenticated = a signed-in member or admin.

alter table public.campuses       enable row level security;
alter table public.categories     enable row level security;
alter table public.profiles       enable row level security;
alter table public.listings       enable row level security;
alter table public.listing_photos enable row level security;
alter table public.price_changes  enable row level security;
alter table public.saved_listings enable row level security;
alter table public.offers         enable row level security;
alter table public.sales          enable row level security;
alter table public.ratings        enable row level security;
alter table public.conversations  enable row level security;
alter table public.messages       enable row level security;
alter table public.blocks         enable row level security;
alter table public.reports        enable row level security;
alter table public.admin_actions  enable row level security;
alter table private.allowed_emails enable row level security;

-- Start from nothing, then open only what is listed below. This also covers
-- older Supabase projects, which open every new table and function by default.
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke execute on functions from anon, authenticated;
alter default privileges revoke execute on functions from public;
revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema private from public, anon, authenticated;

grant select, insert, update, delete on all tables in schema public to service_role;
grant usage on schema private to service_role;
grant execute on function private.run_upkeep() to service_role;

-- ---------------------------------------------------------------------------
-- Helper used by the rules: may the caller see this listing?
-- ---------------------------------------------------------------------------

-- Buyers keep seeing an item they made an offer on or chatted about, also
-- after it is reserved or sold.
create function private.is_involved(listing uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.offers o
                 where o.listing_id = listing and o.buyer_id = (select auth.uid()))
      or exists (select 1 from public.conversations c
                 where c.listing_id = listing and c.buyer_id = (select auth.uid()));
$$;

create function private.sale_is_reported(sale uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.reports r where r.sale_id = sale);
$$;

create function private.conversation_is_reported(conversation uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.reports r where r.conversation_id = conversation);
$$;

revoke execute on function private.is_involved(uuid), private.sale_is_reported(uuid),
  private.conversation_is_reported(uuid) from public;

-- The rules below run these helpers as the caller, so the caller may use them.
-- They stay out of reach of the app, because the API does not serve "private".
grant usage on schema private to anon, authenticated;
grant execute on function private.is_admin(), private.is_active_member(uuid), private.is_involved(uuid),
  private.sale_is_reported(uuid), private.conversation_is_reported(uuid) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Lists: everyone reads, admins manage. Old entries are switched off, not deleted.
-- ---------------------------------------------------------------------------

grant select on public.campuses, public.categories to anon, authenticated;
grant insert (name, position, is_active), update (name, position, is_active)
  on public.campuses to authenticated;
grant insert (slug, name, position, is_active), update (name, position, is_active)
  on public.categories to authenticated;

create policy "everyone reads" on public.campuses for select to anon, authenticated using (true);
create policy "admins add" on public.campuses for insert to authenticated
  with check ((select private.is_admin()));
create policy "admins edit" on public.campuses for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));

create policy "everyone reads" on public.categories for select to anon, authenticated using (true);
create policy "admins add" on public.categories for insert to authenticated
  with check ((select private.is_admin()));
create policy "admins edit" on public.categories for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));

-- ---------------------------------------------------------------------------
-- Profiles: public name, photo and rating. Role and suspension are not granted.
-- ---------------------------------------------------------------------------

grant select (id, full_name, photo_path, campus_id, sales_count, rating_count, rating_average, created_at)
  on public.profiles to anon, authenticated;
grant update (full_name, photo_path, campus_id) on public.profiles to authenticated;

create policy "everyone reads" on public.profiles for select to anon, authenticated using (true);
create policy "members edit their own" on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid())
              and (photo_path is null or photo_path like (select auth.uid())::text || '/%'));

-- ---------------------------------------------------------------------------
-- Listings. New listings and status changes go through the actions, so the
-- status, seller and dates are not in the update grant.
-- ---------------------------------------------------------------------------

grant select on public.listings, public.listing_photos, public.price_changes to anon, authenticated;
grant update (title, description, faults, category_id, condition, price_rwf, campus_id, meeting_place)
  on public.listings to authenticated;

create policy "everyone reads items on sale" on public.listings for select to anon, authenticated
  using (status = 'on_sale' and expires_at > now() and private.is_active_member(seller_id));
create policy "sellers read their own" on public.listings for select to authenticated
  using (seller_id = (select auth.uid()));
create policy "buyers keep reading their deals" on public.listings for select to authenticated
  using (status in ('on_sale', 'reserved', 'sold') and private.is_involved(id));
create policy "admins read all" on public.listings for select to authenticated
  using ((select private.is_admin()));
create policy "sellers edit their own" on public.listings for update to authenticated
  using (seller_id = (select auth.uid()) and (select private.is_active_member((select auth.uid()))))
  with check (seller_id = (select auth.uid()));

-- Photos and price history follow the listing: if you can read it, you can
-- read them. The inner query is limited by the listing rules above.
create policy "readers of the listing" on public.listing_photos for select to anon, authenticated
  using (exists (select 1 from public.listings l where l.id = listing_id));
create policy "readers of the listing" on public.price_changes for select to anon, authenticated
  using (exists (select 1 from public.listings l where l.id = listing_id));

grant select, delete on public.saved_listings to authenticated;
grant insert (member_id, listing_id) on public.saved_listings to authenticated;

create policy "members read their own" on public.saved_listings for select to authenticated
  using (member_id = (select auth.uid()));
create policy "members save what they can read" on public.saved_listings for insert to authenticated
  with check (member_id = (select auth.uid())
              and exists (select 1 from public.listings l where l.id = listing_id));
create policy "members unsave their own" on public.saved_listings for delete to authenticated
  using (member_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- Offers, sales, ratings: read only here; changes go through the actions.
-- ---------------------------------------------------------------------------

grant select on public.offers, public.sales to authenticated;
grant select on public.ratings to anon, authenticated;

create policy "buyers read their own" on public.offers for select to authenticated
  using (buyer_id = (select auth.uid()));
create policy "sellers read offers on their listings" on public.offers for select to authenticated
  using (exists (select 1 from public.listings l
                 where l.id = listing_id and l.seller_id = (select auth.uid())));

create policy "both sides read" on public.sales for select to authenticated
  using ((select auth.uid()) in (seller_id, buyer_id));
create policy "admins read reported sales" on public.sales for select to authenticated
  using ((select private.is_admin()) and private.sale_is_reported(id));

create policy "everyone reads" on public.ratings for select to anon, authenticated using (true);

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------

grant select on public.conversations, public.messages to authenticated;

create policy "both sides read" on public.conversations for select to authenticated
  using ((select auth.uid()) in (seller_id, buyer_id));
create policy "admins read reported chats" on public.conversations for select to authenticated
  using ((select private.is_admin()) and private.conversation_is_reported(id));

-- Follows the two rules above: a message is readable only inside a chat that
-- the caller can read.
create policy "readers of the chat" on public.messages for select to authenticated
  using (exists (select 1 from public.conversations c where c.id = conversation_id));

-- ---------------------------------------------------------------------------
-- Safety
-- ---------------------------------------------------------------------------

grant select, delete on public.blocks to authenticated;
grant insert (blocker_id, blocked_id) on public.blocks to authenticated;

create policy "members read their own" on public.blocks for select to authenticated
  using (blocker_id = (select auth.uid()));
create policy "members block" on public.blocks for insert to authenticated
  with check (blocker_id = (select auth.uid()));
create policy "members unblock" on public.blocks for delete to authenticated
  using (blocker_id = (select auth.uid()));

grant select on public.reports, public.admin_actions to authenticated;

create policy "members read their own" on public.reports for select to authenticated
  using (reporter_id = (select auth.uid()));
create policy "admins read all" on public.reports for select to authenticated
  using ((select private.is_admin()));
create policy "admins read all" on public.admin_actions for select to authenticated
  using ((select private.is_admin()));

-- ---------------------------------------------------------------------------
-- Actions the app may call. Visitors can call none of them.
-- ---------------------------------------------------------------------------

grant execute on function
  public.create_listing(text, text, uuid, text, integer, uuid, text, text[], text),
  public.set_listing_photos(uuid, text[]),
  public.hide_listing(uuid),
  public.relist_listing(uuid),
  public.make_offer(uuid, integer),
  public.withdraw_offer(uuid),
  public.decline_offer(uuid),
  public.accept_offer(uuid),
  public.cancel_sale(uuid, text),
  public.mark_handed_over(uuid),
  public.confirm_received(uuid),
  public.rate_sale(uuid, integer, text),
  public.open_conversation(uuid),
  public.send_message(uuid, text),
  public.mark_conversation_read(uuid),
  public.send_report(text, uuid, text, text),
  public.remove_listing(uuid, text),
  public.suspend_member(uuid, text),
  public.restore_member(uuid, text),
  public.close_report(uuid, boolean, text),
  public.my_account()
to authenticated;
