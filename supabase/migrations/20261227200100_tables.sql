-- CampusCart step 2, part 1: tables, limits and starting lists.
-- Rule numbers (B1 to B17) come from docs/requirements.md.
-- The "private" schema holds helpers that the app can never call through the API.

create schema private;

-- ---------------------------------------------------------------------------
-- Lists kept by admins
-- ---------------------------------------------------------------------------

create table public.campuses (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique check (char_length(name) between 2 and 60),
  position    integer not null default 0,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.categories (
  id          uuid primary key default gen_random_uuid(),
  slug        text not null unique check (slug ~ '^[a-z][a-z0-9-]{1,39}$'),
  name        text not null unique check (char_length(name) between 2 and 60),
  position    integer not null default 0,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Members
-- ---------------------------------------------------------------------------

-- One row per confirmed account. The email stays in auth.users, so it can
-- never leak through this table (B13).
create table public.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  full_name     text not null check (char_length(btrim(full_name)) between 2 and 60),
  photo_path    text check (char_length(photo_path) <= 300),
  campus_id     uuid references public.campuses (id),
  role          text not null default 'member' check (role in ('member', 'admin')),
  suspended_at  timestamptz,
  -- Totals kept by the database itself, from completed sales only (B12).
  sales_count   integer not null default 0 check (sales_count >= 0),
  rating_count  integer not null default 0 check (rating_count >= 0),
  rating_sum    integer not null default 0 check (rating_sum >= 0),
  rating_average numeric(3, 2) generated always as (
    case when rating_count = 0 then null else rating_sum::numeric / rating_count end
  ) stored,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index profiles_campus_idx on public.profiles (campus_id);

-- Addresses outside ur.ac.rw that may still join, for demo accounts (B1).
create table private.allowed_emails (
  email       text primary key check (email = lower(email)),
  note        text not null,
  created_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Listings
-- ---------------------------------------------------------------------------

create table public.listings (
  id             uuid primary key default gen_random_uuid(),
  seller_id      uuid not null references public.profiles (id),
  category_id    uuid not null references public.categories (id),
  campus_id      uuid not null references public.campuses (id),
  title          text not null check (char_length(btrim(title)) between 3 and 80),
  description    text not null check (char_length(btrim(description)) between 10 and 2000),
  faults         text not null default '' check (char_length(faults) <= 500),
  condition      text not null check (condition in ('new', 'like_new', 'good', 'fair', 'worn')),
  price_rwf      integer not null check (price_rwf between 100 and 5000000),
  meeting_place  text not null check (char_length(btrim(meeting_place)) between 2 and 120),
  status         text not null default 'on_sale'
                 check (status in ('on_sale', 'reserved', 'sold', 'hidden', 'expired', 'removed')),
  expires_at     timestamptz not null default now() + interval '60 days',
  search         tsvector generated always as (
                   to_tsvector('simple', title || ' ' || description)
                 ) stored,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  -- Lets sales and conversations prove that their seller owns the listing.
  unique (id, seller_id)
);

create index listings_newest_idx on public.listings (created_at desc) where status = 'on_sale';
create index listings_price_idx on public.listings (price_rwf) where status = 'on_sale';
create index listings_seller_idx on public.listings (seller_id, status);
create index listings_category_idx on public.listings (category_id);
create index listings_campus_idx on public.listings (campus_id);
create index listings_expiry_idx on public.listings (expires_at) where status = 'on_sale';
create index listings_search_idx on public.listings using gin (search);

-- Only the path of the file is kept here; the photo itself goes to storage.
create table public.listing_photos (
  id          uuid primary key default gen_random_uuid(),
  listing_id  uuid not null references public.listings (id),
  path        text not null unique check (char_length(path) between 5 and 300),
  position    integer not null check (position between 1 and 5),
  created_at  timestamptz not null default now(),
  unique (listing_id, position)
);

create table public.price_changes (
  id             uuid primary key default gen_random_uuid(),
  listing_id     uuid not null references public.listings (id),
  old_price_rwf  integer not null,
  new_price_rwf  integer not null,
  created_at     timestamptz not null default now(),
  check (old_price_rwf <> new_price_rwf)
);

create index price_changes_listing_idx on public.price_changes (listing_id, created_at);

create table public.saved_listings (
  member_id   uuid not null references public.profiles (id) on delete cascade,
  listing_id  uuid not null references public.listings (id),
  created_at  timestamptz not null default now(),
  primary key (member_id, listing_id)
);

create index saved_listings_listing_idx on public.saved_listings (listing_id);

-- ---------------------------------------------------------------------------
-- Offers, sales and ratings
-- ---------------------------------------------------------------------------

create table public.offers (
  id          uuid primary key default gen_random_uuid(),
  listing_id  uuid not null references public.listings (id),
  buyer_id    uuid not null references public.profiles (id),
  amount_rwf  integer not null check (amount_rwf between 100 and 5000000),
  status      text not null default 'open'
              check (status in ('open', 'accepted', 'declined', 'withdrawn', 'expired')),
  expires_at  timestamptz not null default now() + interval '48 hours',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- B8: one open offer per buyer and listing. B9: one accepted offer at a time
-- is guaranteed by sales_one_per_listing below.
create unique index offers_one_open_idx on public.offers (listing_id, buyer_id) where status = 'open';
create index offers_buyer_idx on public.offers (buyer_id, created_at desc);
create index offers_listing_idx on public.offers (listing_id, status);
create index offers_expiry_idx on public.offers (expires_at) where status = 'open';

create table public.sales (
  id              uuid primary key default gen_random_uuid(),
  offer_id        uuid not null unique references public.offers (id),
  listing_id      uuid not null,
  seller_id       uuid not null references public.profiles (id),
  buyer_id        uuid not null references public.profiles (id),
  price_rwf       integer not null check (price_rwf between 100 and 5000000),
  status          text not null default 'reserved' check (status in ('reserved', 'completed', 'cancelled')),
  handed_over_at  timestamptz,
  received_at     timestamptz,
  completed_at    timestamptz,
  cancelled_by    uuid references public.profiles (id),
  cancel_reason   text check (char_length(btrim(cancel_reason)) between 3 and 300),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  foreign key (listing_id, seller_id) references public.listings (id, seller_id),
  check (buyer_id <> seller_id),
  check ((status = 'completed') = (completed_at is not null)),
  check ((status = 'cancelled') = (cancel_reason is not null))
);

-- B9: even if two offers were accepted at the same moment, the second sale
-- could not be saved.
create unique index sales_one_per_listing on public.sales (listing_id) where status <> 'cancelled';
create index sales_seller_idx on public.sales (seller_id, created_at desc);
create index sales_buyer_idx on public.sales (buyer_id, created_at desc);

create table public.ratings (
  id          uuid primary key default gen_random_uuid(),
  sale_id     uuid not null references public.sales (id),
  rater_id    uuid not null references public.profiles (id),
  rated_id    uuid not null references public.profiles (id),
  stars       integer not null check (stars between 1 and 5),
  comment     text not null default '' check (char_length(comment) <= 500),
  created_at  timestamptz not null default now(),
  unique (sale_id, rater_id),
  check (rater_id <> rated_id)
);

create index ratings_rated_idx on public.ratings (rated_id, created_at desc);
create index ratings_rater_idx on public.ratings (rater_id);

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------

create table public.conversations (
  id               uuid primary key default gen_random_uuid(),
  listing_id       uuid not null,
  seller_id        uuid not null references public.profiles (id),
  buyer_id         uuid not null references public.profiles (id),
  last_message_at  timestamptz,
  buyer_read_at    timestamptz,
  seller_read_at   timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (listing_id, buyer_id),
  foreign key (listing_id, seller_id) references public.listings (id, seller_id),
  check (buyer_id <> seller_id)
);

create index conversations_buyer_idx on public.conversations (buyer_id, last_message_at desc);
create index conversations_seller_idx on public.conversations (seller_id, last_message_at desc);

create table public.messages (
  id               uuid primary key default gen_random_uuid(),
  conversation_id  uuid not null references public.conversations (id),
  sender_id        uuid not null references public.profiles (id),
  body             text not null check (char_length(btrim(body)) between 1 and 2000),
  -- clock_timestamp() keeps messages in order even inside one transaction.
  created_at       timestamptz not null default clock_timestamp()
);

create index messages_conversation_idx on public.messages (conversation_id, created_at);
create index messages_sender_idx on public.messages (sender_id);

-- ---------------------------------------------------------------------------
-- Safety
-- ---------------------------------------------------------------------------

create table public.blocks (
  blocker_id  uuid not null references public.profiles (id) on delete cascade,
  blocked_id  uuid not null references public.profiles (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create index blocks_blocked_idx on public.blocks (blocked_id);

-- A report is about exactly one thing: a listing, a member, a chat or a sale.
create table public.reports (
  id               uuid primary key default gen_random_uuid(),
  reporter_id      uuid not null references public.profiles (id),
  listing_id       uuid references public.listings (id),
  member_id        uuid references public.profiles (id),
  conversation_id  uuid references public.conversations (id),
  sale_id          uuid references public.sales (id),
  reason           text not null
                   check (reason in ('fake_photo', 'wrong_item', 'not_received', 'scam', 'rude', 'forbidden_item', 'other')),
  details          text not null default '' check (char_length(details) <= 1000),
  status           text not null default 'open' check (status in ('open', 'upheld', 'dismissed')),
  closed_by        uuid references public.profiles (id),
  closed_at        timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (num_nonnulls(listing_id, member_id, conversation_id, sale_id) = 1),
  check ((status = 'open') = (closed_at is null))
);

create index reports_open_idx on public.reports (created_at) where status = 'open';
create index reports_reporter_idx on public.reports (reporter_id);
create index reports_listing_idx on public.reports (listing_id);
create index reports_member_idx on public.reports (member_id);
create index reports_conversation_idx on public.reports (conversation_id);
create index reports_sale_idx on public.reports (sale_id);

create table public.admin_actions (
  id          uuid primary key default gen_random_uuid(),
  admin_id    uuid not null references public.profiles (id),
  action      text not null
              check (action in ('remove_listing', 'suspend_member', 'restore_member', 'uphold_report', 'dismiss_report')),
  listing_id  uuid references public.listings (id),
  member_id   uuid references public.profiles (id),
  report_id   uuid references public.reports (id),
  reason      text not null check (char_length(btrim(reason)) between 3 and 500),
  created_at  timestamptz not null default now(),
  check (num_nonnulls(listing_id, member_id, report_id) = 1)
);

create index admin_actions_newest_idx on public.admin_actions (created_at desc);
create index admin_actions_admin_idx on public.admin_actions (admin_id);

-- ---------------------------------------------------------------------------
-- Starting lists
-- ---------------------------------------------------------------------------

insert into public.campuses (name, position) values
  ('Nyarugenge', 1), ('Gikondo', 2), ('Remera', 3), ('Huye', 4),
  ('Rukara', 5), ('Busogo', 6), ('Nyagatare', 7);

insert into public.categories (slug, name, position) values
  ('books', 'Books', 1), ('clothing', 'Clothing', 2), ('electronics', 'Electronics', 3),
  ('furniture', 'Furniture', 4), ('others', 'Others', 5);
