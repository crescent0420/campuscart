-- CampusCart step 4: photo storage, live chat, sign-up check, scheduled work
-- and the admin's member list and figures. Requests are in docs/api.md.

-- ---------------------------------------------------------------------------
-- Photo storage
-- ---------------------------------------------------------------------------

-- Public buckets: anyone with the address can open a photo, as on any shop
-- page. Type and size are checked by the storage service on every upload.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('listing-photos', 'listing-photos', true, 5 * 1024 * 1024, array['image/jpeg', 'image/png', 'image/webp']),
  ('profile-photos', 'profile-photos', true, 2 * 1024 * 1024, array['image/jpeg', 'image/png', 'image/webp']);

-- Is this file shown somewhere? Used photos cannot be deleted, because a
-- buyer's sale would lose its pictures.
create function private.photo_in_use(bucket text, path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select case bucket
    when 'listing-photos' then exists (select 1 from public.listing_photos p where p.path = photo_in_use.path)
    when 'profile-photos' then exists (select 1 from public.profiles p where p.photo_path = photo_in_use.path)
    else true
  end;
$$;

-- Members upload into the folder named after their own id. Ten files that are
-- not used yet is enough for two listings; the limit keeps one account from
-- filling the free 1 GB.
create function private.can_upload(bucket text, path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.is_active_member((select auth.uid()))
    and path ~ ('^' || (select auth.uid())::text || '/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$')
    and (
      select count(*) from storage.objects o
      where o.bucket_id = bucket
        and o.name like (select auth.uid())::text || '/%'
        and not private.photo_in_use(o.bucket_id, o.name)
    ) < 10;
$$;

create policy "members upload their own photos" on storage.objects for insert to authenticated
  with check (bucket_id in ('listing-photos', 'profile-photos') and private.can_upload(bucket_id, name));
create policy "members list their own photos" on storage.objects for select to authenticated
  using (bucket_id in ('listing-photos', 'profile-photos')
         and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "members delete their unused photos" on storage.objects for delete to authenticated
  using (bucket_id in ('listing-photos', 'profile-photos')
         and (storage.foldername(name))[1] = (select auth.uid())::text
         and not private.photo_in_use(bucket_id, name));

-- Same as before, plus one check: the photo must really be in storage.
create or replace function private.save_photos(listing uuid, owner uuid, paths text[])
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if coalesce(cardinality(paths), 0) not between 1 and 5 then
    perform private.fail('PHOTO_COUNT', 'Add 1 to 5 photos.');
  end if;
  if exists (
    select 1 from unnest(paths) as p(path)
    where p.path is null or p.path !~ ('^' || owner::text || '/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$')
  ) then
    perform private.fail('PHOTO_NOT_YOURS', 'Use photos you uploaded yourself.');
  end if;
  if exists (
    select 1 from unnest(paths) as p(path)
    where not exists (select 1 from storage.objects o where o.bucket_id = 'listing-photos' and o.name = p.path)
  ) then
    perform private.fail('PHOTO_NOT_UPLOADED', 'Upload the photo first.');
  end if;
  delete from public.listing_photos where listing_id = listing;
  insert into public.listing_photos (listing_id, path, position)
  select listing, p.path, p.position from unnest(paths) with ordinality as p(path, position);
exception when unique_violation then
  perform private.fail('PHOTO_USED_TWICE', 'Each photo can be used once.');
end;
$$;

-- ---------------------------------------------------------------------------
-- Live chat: the app hears about new messages. The reading rules on
-- "messages" decide who receives each one.
-- ---------------------------------------------------------------------------

alter publication supabase_realtime add table public.messages;

-- ---------------------------------------------------------------------------
-- B1: a clear answer for addresses outside the university. The trigger on
-- auth.users stays as the last word if this hook is ever switched off.
-- ---------------------------------------------------------------------------

create function private.before_user_created(event jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
begin
  if private.email_allowed(event -> 'user' ->> 'email') then
    return '{}'::jsonb;
  end if;
  return jsonb_build_object('error', jsonb_build_object('http_code', 403, 'message', 'EMAIL_NOT_ALLOWED'));
end;
$$;

-- ---------------------------------------------------------------------------
-- Work done by the clock: expired listings and offers, and sales that
-- complete 3 days after the handover.
-- ---------------------------------------------------------------------------

create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule('campuscart-upkeep', '*/5 * * * *', 'select private.run_upkeep()');
select cron.schedule('campuscart-cron-log', '15 1 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '7 days'$$);

-- ---------------------------------------------------------------------------
-- Admin: find members (A2) and real figures (A4)
-- ---------------------------------------------------------------------------

create function public.admin_members(search text default '', suspended_only boolean default false)
returns table (id uuid, full_name text, role text, suspended_at timestamptz, sales_count integer,
               open_reports bigint, created_at timestamptz)
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_admin();
  return query
    select p.id, p.full_name, p.role, p.suspended_at, p.sales_count,
           (select count(*) from public.reports r where r.member_id = p.id and r.status = 'open'),
           p.created_at
    from public.profiles p
    where strpos(lower(p.full_name), lower(btrim(coalesce(admin_members.search, '')))) > 0
      and (p.suspended_at is not null or not coalesce(admin_members.suspended_only, false))
    order by p.full_name, p.id
    limit 50;
end;
$$;

create function public.dashboard_figures()
returns table (members bigint, listings_on_sale bigint, sales_completed bigint, reports_open bigint)
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_admin();
  return query select
    (select count(*) from public.profiles),
    (select count(*) from public.listings l where l.status = 'on_sale' and l.expires_at > now()
       and private.is_active_member(l.seller_id)),
    (select count(*) from public.sales s where s.status = 'completed'),
    (select count(*) from public.reports r where r.status = 'open');
end;
$$;

-- ---------------------------------------------------------------------------
-- Permissions for the new functions
-- ---------------------------------------------------------------------------

revoke execute on all functions in schema private from public;
grant execute on function private.photo_in_use(text, text), private.can_upload(text, text) to authenticated;
grant execute on function public.admin_members(text, boolean), public.dashboard_figures() to authenticated;
grant usage on schema private to supabase_auth_admin;
grant execute on function private.before_user_created(jsonb) to supabase_auth_admin;
