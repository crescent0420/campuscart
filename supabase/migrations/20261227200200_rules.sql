-- CampusCart step 2, part 2: rules the database applies to every change,
-- whoever makes it. Errors carry a short code for the app and a plain hint.

create function private.fail(code text, hint text)
returns void
language plpgsql
set search_path = ''
as $$
begin
  raise exception using errcode = 'P0001', message = code, hint = hint;
end;
$$;

-- ---------------------------------------------------------------------------
-- updated_at
-- ---------------------------------------------------------------------------

create function private.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger touch before update on public.campuses for each row execute function private.touch_updated_at();
create trigger touch before update on public.categories for each row execute function private.touch_updated_at();
create trigger touch before update on public.profiles for each row execute function private.touch_updated_at();
create trigger touch before update on public.listings for each row execute function private.touch_updated_at();
create trigger touch before update on public.offers for each row execute function private.touch_updated_at();
create trigger touch before update on public.sales for each row execute function private.touch_updated_at();
create trigger touch before update on public.conversations for each row execute function private.touch_updated_at();
create trigger touch before update on public.reports for each row execute function private.touch_updated_at();

-- ---------------------------------------------------------------------------
-- B1 and B2: who can join
-- ---------------------------------------------------------------------------

-- Accepts name@ur.ac.rw and name@stud.ur.ac.rw, but not name@fakeur.ac.rw.
create function private.email_allowed(address text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    lower(address) ~ '^[^@[:space:]]+@([a-z0-9-]+\.)*ur\.ac\.rw$'
    or exists (select 1 from private.allowed_emails a where a.email = lower(address)),
    false
  );
$$;

create function private.check_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.email_allowed(new.email) then
    perform private.fail('EMAIL_NOT_ALLOWED', 'Use your University of Rwanda email address.');
  end if;
  return new;
end;
$$;

create trigger campuscart_check_email
  before insert or update of email on auth.users
  for each row execute function private.check_email();

-- A profile appears only once the emailed code has been confirmed. The role
-- is never taken from the sign-up form, so nobody can join as an admin.
create function private.create_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  given_name text := left(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), 60);
begin
  if new.email_confirmed_at is not null then
    insert into public.profiles (id, full_name)
    values (new.id, case when char_length(btrim(given_name)) >= 2 then given_name else 'New member' end)
    on conflict (id) do nothing;
  end if;
  return new;
end;
$$;

create trigger campuscart_create_profile
  after insert or update of email_confirmed_at on auth.users
  for each row execute function private.create_profile();

-- ---------------------------------------------------------------------------
-- Listings: status flow, price history and locked fields
-- ---------------------------------------------------------------------------

create function private.check_listing_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.seller_id <> old.seller_id then
    perform private.fail('SELLER_FIXED', 'A listing cannot move to another seller.');
  end if;

  -- The arrows in the status drawing, plus removal by an admin.
  if new.status <> old.status and not (
    (old.status = 'on_sale' and new.status in ('reserved', 'hidden', 'expired', 'removed'))
    or (old.status = 'reserved' and new.status in ('on_sale', 'sold', 'removed'))
    or (old.status = 'hidden' and new.status in ('on_sale', 'removed'))
    or (old.status = 'expired' and new.status in ('on_sale', 'removed'))
  ) then
    perform private.fail('STATUS_NOT_ALLOWED',
      format('A listing cannot go from %s to %s.', old.status, new.status));
  end if;

  if (new.title, new.description, new.faults, new.category_id, new.condition,
      new.price_rwf, new.campus_id, new.meeting_place)
     is distinct from
     (old.title, old.description, old.faults, old.category_id, old.condition,
      old.price_rwf, old.campus_id, old.meeting_place)
  then
    -- B4: an accepted offer fixes the price, and sold items stay as they were.
    if old.status in ('reserved', 'sold', 'removed') then
      perform private.fail('LISTING_LOCKED', 'This listing can no longer be edited.');
    end if;

    -- B5: buyers must still get the item they made an offer for.
    if (new.title, new.category_id, new.condition)
       is distinct from (old.title, old.category_id, old.condition)
       and exists (select 1 from public.offers o where o.listing_id = old.id)
    then
      perform private.fail('LISTING_HAS_OFFERS',
        'Title, category and condition cannot change once someone has made an offer.');
    end if;
  end if;

  return new;
end;
$$;

create trigger check_change
  before update on public.listings
  for each row execute function private.check_listing_change();

create function private.check_listing_lists()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (tg_op = 'INSERT' or new.category_id <> old.category_id)
     and not exists (select 1 from public.categories c where c.id = new.category_id and c.is_active)
  then
    perform private.fail('CATEGORY_NOT_AVAILABLE', 'Choose another category.');
  end if;
  if (tg_op = 'INSERT' or new.campus_id <> old.campus_id)
     and not exists (select 1 from public.campuses c where c.id = new.campus_id and c.is_active)
  then
    perform private.fail('CAMPUS_NOT_AVAILABLE', 'Choose another campus.');
  end if;
  return new;
end;
$$;

create trigger check_lists
  before insert or update on public.listings
  for each row execute function private.check_listing_lists();

-- B4: every price change is saved.
create function private.save_price_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.price_changes (listing_id, old_price_rwf, new_price_rwf)
  values (new.id, old.price_rwf, new.price_rwf);
  return null;
end;
$$;

create trigger save_price_change
  after update of price_rwf on public.listings
  for each row when (old.price_rwf <> new.price_rwf)
  execute function private.save_price_change();

-- B3: a listing always has at least one photo. Checked at the end of the
-- transaction, so photos can be saved or replaced just after the listing.
create function private.check_has_photo()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target uuid;
begin
  if tg_table_name = 'listings' then
    target := new.id;
  else
    target := old.listing_id;
  end if;
  if exists (select 1 from public.listings l where l.id = target)
     and not exists (select 1 from public.listing_photos p where p.listing_id = target)
  then
    perform private.fail('PHOTO_REQUIRED', 'Add at least one photo.');
  end if;
  return null;
end;
$$;

create constraint trigger needs_photo
  after insert on public.listings
  deferrable initially deferred
  for each row execute function private.check_has_photo();

create constraint trigger needs_photo
  after delete or update on public.listing_photos
  deferrable initially deferred
  for each row execute function private.check_has_photo();

-- ---------------------------------------------------------------------------
-- B12: totals on the profile come only from completed sales
-- ---------------------------------------------------------------------------

create function private.count_sale()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.profiles set sales_count = sales_count + 1 where id = new.seller_id;
  return null;
end;
$$;

create trigger count_sale
  after update of status on public.sales
  for each row when (old.status <> 'completed' and new.status = 'completed')
  execute function private.count_sale();

create function private.count_rating()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.profiles
  set rating_count = rating_count + 1, rating_sum = rating_sum + new.stars
  where id = new.rated_id;
  return null;
end;
$$;

create trigger count_rating
  after insert on public.ratings
  for each row execute function private.count_rating();

-- A finished or cancelled sale never changes again.
create function private.check_sale_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.status <> 'reserved' then
    perform private.fail('SALE_CLOSED', 'This sale is already finished or cancelled.');
  end if;
  if (new.offer_id, new.listing_id, new.seller_id, new.buyer_id, new.price_rwf)
     is distinct from (old.offer_id, old.listing_id, old.seller_id, old.buyer_id, old.price_rwf)
  then
    perform private.fail('SALE_FIXED', 'The price and the people in a sale cannot change.');
  end if;
  return new;
end;
$$;

create trigger check_change
  before update on public.sales
  for each row execute function private.check_sale_change();

-- ---------------------------------------------------------------------------
-- B16: history is never deleted
-- ---------------------------------------------------------------------------

create function private.keep_history()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform private.fail('HISTORY_KEPT', format('Rows in %s are kept forever.', tg_table_name));
  return null;
end;
$$;

create trigger keep_history before delete on public.sales for each row execute function private.keep_history();
create trigger keep_history before delete or update on public.ratings for each row execute function private.keep_history();
create trigger keep_history before delete or update on public.admin_actions for each row execute function private.keep_history();
create trigger keep_history before delete or update on public.price_changes for each row execute function private.keep_history();
