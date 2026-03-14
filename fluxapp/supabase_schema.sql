-- FLUX Supabase schema
-- Tables: profiles, user_vehicles, posts, issues
-- Includes RLS policies oriented for:
-- - Public read access for feed-style content
-- - Authenticated users can create/update their own data

-- Enable required extensions (Supabase usually has pgcrypto enabled)
create extension if not exists "pgcrypto";

-- PROFILES
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  nickname text not null,
  avatar_url text,
  helper_points integer not null default 0,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.profiles enable row level security;

-- Anyone can read profiles
create policy "Public read profiles"
  on public.profiles
  for select
  using (true);

-- Logged-in user can insert own profile
create policy "Users insert own profile"
  on public.profiles
  for insert
  with check (auth.uid() = id);

-- Logged-in user can update own profile
create policy "Users update own profile"
  on public.profiles
  for update
  using (auth.uid() = id)
  with check (auth.uid() = id);


-- USER VEHICLES (garage: brand -> model selection; display uses model_id -> car_models + brands)
create table if not exists public.user_vehicles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  make text not null,
  model text not null,
  vehicle_photo_url text,
  is_active boolean not null default false,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.user_vehicles enable row level security;

-- Anyone can read vehicle info (for avatars, feed context, etc.)
create policy "Public read vehicles"
  on public.user_vehicles
  for select
  using (true);

-- Owners manage their vehicles
create policy "Users insert own vehicles"
  on public.user_vehicles
  for insert
  with check (auth.uid() = user_id);

create policy "Users update own vehicles"
  on public.user_vehicles
  for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users delete own vehicles"
  on public.user_vehicles
  for delete
  using (auth.uid() = user_id);

-- BRANDS (Premium Garage)
create table if not exists public.brands (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  logo_url text,
  created_at timestamptz not null default timezone('utc'::text, now())
);
alter table public.brands enable row level security;
create policy "Public read brands" on public.brands for select using (true);

-- CAR_MODELS (modeller; "model" reserved)
create table if not exists public.car_models (
  id uuid primary key default gen_random_uuid(),
  brand_id uuid not null references public.brands (id) on delete cascade,
  name text not null,
  image_url text,
  created_at timestamptz not null default timezone('utc'::text, now())
);
alter table public.car_models enable row level security;
create policy "Public read car_models" on public.car_models for select using (true);

-- PROFILES: seçili araç (garage card)
alter table public.profiles
  add column if not exists car_model_id uuid references public.car_models (id) on delete set null;

-- USER_VEHICLES: garage flow uses model_id (Brand -> Model); add after car_models exists
alter table public.user_vehicles
  add column if not exists model_id uuid references public.car_models (id) on delete set null;

-- POSTS
create type public.post_type as enum ('quick', 'story', 'ad');

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  type public.post_type not null default 'quick',
  content text,
  title text,
  trip_data jsonb,
  vehicle_id uuid references public.user_vehicles (id) on delete set null,
  is_sponsored boolean not null default false,
  action_link text,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.posts enable row level security;

-- Anyone (including anon) can read posts
create policy "Public read posts"
  on public.posts
  for select
  using (true);

-- Authenticated users can create their own posts
create policy "Users insert own posts"
  on public.posts
  for insert
  with check (auth.uid() = user_id);

-- Authenticated users can update their own posts
create policy "Users update own posts"
  on public.posts
  for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Authenticated users can delete their own posts
create policy "Users delete own posts"
  on public.posts
  for delete
  using (auth.uid() = user_id);


-- NEWS (Haberler tab)
create table if not exists public.news (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  content text not null,
  image_url text,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.news enable row level security;

create policy "Public read news"
  on public.news for select using (true);


-- ISSUES (Problem Hub)
create type public.issue_status as enum ('open', 'resolved');

create table if not exists public.issues (
  id uuid primary key default gen_random_uuid(),
  status public.issue_status not null default 'open',
  title text not null,
  description text not null,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  helper_id uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default timezone('utc'::text, now()),
  resolved_at timestamptz
);

alter table public.issues enable row level security;

-- Anyone can read issues to browse the Problem Hub
create policy "Public read issues"
  on public.issues
  for select
  using (true);

-- Any authenticated user can open a new issue for themselves
create policy "Users insert own issues"
  on public.issues
  for insert
  with check (auth.uid() = owner_id);

-- Owner can update their issue (e.g., description, status)
create policy "Owner updates own issues"
  on public.issues
  for update
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

-- Helper can mark as resolved & set helper_id when helping
create policy "Helper can resolve issue"
  on public.issues
  for update
  using (auth.uid() = helper_id or auth.uid() = owner_id)
  with check (true);

-- Optionally, owners can delete their issues
create policy "Owner deletes own issues"
  on public.issues
  for delete
  using (auth.uid() = owner_id);


-- HELPER POINTS AWARDING (simple SQL helper function)
-- When an issue is resolved and a helper_id is set, increment helper_points.
create or replace function public.increment_helper_points()
returns trigger as $$
begin
  if new.status = 'resolved'::public.issue_status
     and new.helper_id is not null
     and (old.status is distinct from new.status or old.helper_id is distinct from new.helper_id)
  then
    update public.profiles
      set helper_points = helper_points + 1
      where id = new.helper_id;
  end if;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists trigger_increment_helper_points on public.issues;

create trigger trigger_increment_helper_points
after update on public.issues
for each row
execute procedure public.increment_helper_points();


-- COMMUNITIES (vehicle-based groups)
create table if not exists public.communities (
  id uuid primary key default gen_random_uuid(),
  name text not null,        -- e.g. "BMW 3 Serisi"
  brand text not null,       -- e.g. "BMW"
  model text not null,       -- e.g. "3 Serisi"
  image_url text,            -- optional community cover/avatar
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.communities enable row level security;

-- Anyone can read communities to browse list
create policy if not exists "Public read communities"
  on public.communities
  for select
  using (true);

-- Any authenticated user may create/update communities (can be tightened later)
create policy if not exists "Users insert communities"
  on public.communities
  for insert
  with check (auth.role() = 'authenticated');

create policy if not exists "Users update communities"
  on public.communities
  for update
  using (auth.role() = 'authenticated')
  with check (auth.role() = 'authenticated');


-- MESSAGES (per-community, per-channel chat)
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  content text not null,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  community_id uuid not null references public.communities (id) on delete cascade,
  channel_type text not null check (channel_type in ('general', 'technical')),
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.messages enable row level security;

-- Anyone can read messages (public communities)
create policy if not exists "Public read messages"
  on public.messages
  for select
  using (true);

-- Authenticated users can send messages as themselves
create policy if not exists "Users insert own messages"
  on public.messages
  for insert
  with check (auth.uid() = sender_id);

-- Message authors can edit/delete their own messages
create policy if not exists "Users update own messages"
  on public.messages
  for update
  using (auth.uid() = sender_id)
  with check (auth.uid() = sender_id);

create policy if not exists "Users delete own messages"
  on public.messages
  for delete
  using (auth.uid() = sender_id);


-- SUPPORT POSTS (community-specific Q&A / tickets)
create table if not exists public.support_posts (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  title text not null,
  description text not null,
  image_url text,
  status public.issue_status not null default 'open',
  created_at timestamptz not null default timezone('utc'::text, now()),
  resolved_at timestamptz
);

alter table public.support_posts enable row level security;

-- Anyone can read support posts inside a community
create policy if not exists "Public read support_posts"
  on public.support_posts
  for select
  using (true);

-- Owners create their own support posts
create policy if not exists "Users insert own support_posts"
  on public.support_posts
  for insert
  with check (auth.uid() = owner_id);

-- Owners can update their own posts (e.g. description, status)
create policy if not exists "Owner updates own support_posts"
  on public.support_posts
  for update
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

-- Optionally allow delete by owner
create policy if not exists "Owner deletes own support_posts"
  on public.support_posts
  for delete
  using (auth.uid() = owner_id);

-- Comments on support posts (tickets)
create table if not exists public.support_post_comments (
  id uuid primary key default gen_random_uuid(),
  support_post_id uuid not null references public.support_posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  content text not null,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.support_post_comments enable row level security;

create policy if not exists "Public read support_post_comments"
  on public.support_post_comments for select using (true);

create policy if not exists "Users insert support_post_comments"
  on public.support_post_comments for insert with check (auth.uid() = user_id);


-- DM: rooms, room_participants, dm_messages (1-on-1 direct messages)
create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  is_group boolean not null default false,
  created_at timestamptz not null default timezone('utc'::text, now())
);
alter table public.rooms enable row level security;
create policy "Users can read rooms they participate in" on public.rooms for select
  using (exists (select 1 from public.room_participants rp where rp.room_id = rooms.id and rp.user_id = auth.uid()));
create policy "Authenticated users can insert rooms" on public.rooms for insert with check (auth.role() = 'authenticated');

create table if not exists public.room_participants (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default timezone('utc'::text, now()),
  unique(room_id, user_id)
);
alter table public.room_participants enable row level security;
create policy "Users can read participants of their rooms" on public.room_participants for select
  using (exists (select 1 from public.room_participants rp where rp.room_id = room_participants.room_id and rp.user_id = auth.uid()));
create policy "Users can insert participants when creating/joining room" on public.room_participants for insert
  with check (auth.uid() = user_id or exists (select 1 from public.room_participants rp where rp.room_id = room_participants.room_id and rp.user_id = auth.uid()));

create table if not exists public.dm_messages (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  content text not null,
  created_at timestamptz not null default timezone('utc'::text, now())
);
alter table public.dm_messages enable row level security;
create policy "Users can read dm_messages in rooms they participate in" on public.dm_messages for select
  using (exists (select 1 from public.room_participants rp where rp.room_id = dm_messages.room_id and rp.user_id = auth.uid()));
create policy "Users can insert dm_messages as themselves in their rooms" on public.dm_messages for insert
  with check (auth.uid() = sender_id and exists (select 1 from public.room_participants rp where rp.room_id = dm_messages.room_id and rp.user_id = auth.uid()));
create policy "Users can update own dm_messages" on public.dm_messages for update using (auth.uid() = sender_id) with check (auth.uid() = sender_id);
create policy "Users can delete own dm_messages" on public.dm_messages for delete using (auth.uid() = sender_id);

-- USER FCM TOKENS (push notification targets)
create table if not exists public.user_fcm_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  fcm_token text not null,
  platform text not null check (platform in ('android', 'ios', 'web', 'macos', 'windows', 'linux', 'unknown')),
  updated_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.user_fcm_tokens enable row level security;

create policy if not exists "Users read own fcm tokens"
  on public.user_fcm_tokens
  for select
  using (auth.uid() = user_id);

create policy if not exists "Users upsert own fcm tokens"
  on public.user_fcm_tokens
  for insert
  with check (auth.uid() = user_id);

create policy if not exists "Users update own fcm tokens"
  on public.user_fcm_tokens
  for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- ALTER STATEMENTS FOR SOFT DELETE AND HELPFUL SYSTEM
alter table public.support_posts
  add column if not exists is_deleted boolean not null default false,
  add column if not exists helpful_count integer not null default 0;

-- UPVOTES TABLE
create table if not exists public.support_post_upvotes (
  id uuid primary key default gen_random_uuid(),
  support_post_id uuid not null references public.support_posts (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default timezone('utc'::text, now()),
  unique(support_post_id, profile_id)
);

alter table public.support_post_upvotes enable row level security;
create policy "Public read support_post_upvotes" on public.support_post_upvotes for select using (true);
create policy "Users insert own upvotes" on public.support_post_upvotes for insert with check (auth.uid() = profile_id);
create policy "Users delete own upvotes" on public.support_post_upvotes for delete using (auth.uid() = profile_id);

-- FUNCTION to toggle helpful vote
create or replace function public.toggle_support_post_upvote(p_post_id uuid)
returns void as $$
declare
  v_user_id uuid;
  v_exists boolean;
begin
  v_user_id := auth.uid();
  if v_user_id is null then return; end if;

  select exists(select 1 from public.support_post_upvotes where support_post_id = p_post_id and profile_id = v_user_id) into v_exists;

  if v_exists then
    delete from public.support_post_upvotes where support_post_id = p_post_id and profile_id = v_user_id;
    update public.support_posts set helpful_count = helpful_count - 1 where id = p_post_id;
  else
    insert into public.support_post_upvotes (support_post_id, profile_id) values (p_post_id, v_user_id);
    update public.support_posts set helpful_count = helpful_count + 1 where id = p_post_id;
  end if;
end;
$$ language plpgsql security definer;
grant execute on function public.toggle_support_post_upvote(uuid) to authenticated;

-- Empty Solution Soft Delete Trigger
create or replace function public.check_empty_solution_trigger()
returns trigger as $$
declare
  v_comment_cnt int;
begin
  if new.status::text = 'resolved' and old.status::text = 'open' then
     select count(*) into v_comment_cnt from public.support_post_comments where support_post_id = new.id;
     if v_comment_cnt = 0 then
        new.is_deleted = true;
     end if;
  end if;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists trg_empty_solution_soft_delete on public.support_posts;
create trigger trg_empty_solution_soft_delete
before update on public.support_posts
for each row
execute function public.check_empty_solution_trigger();

-- 14 Days Time-out Rule
-- Bu islem cron (pg_cron) ile yapilabilir. Supabase SQL ekraninda eger pg_cron aciksa su satiri calistirabilirsiniz:
-- create extension if not exists pg_cron;
-- select cron.schedule('soft_delete_old_tickets', '0 0 * * *', $$
--   update public.support_posts p
--   set is_deleted = true
--   where p.status = 'open'
--     and p.is_deleted = false
--     and p.created_at < now() - interval '14 days'
--     and not exists (
--       select 1 from public.support_post_comments spc
--       where spc.support_post_id = p.id
--       and spc.created_at >= now() - interval '14 days'
--     );
--   );
-- $$);

-- SHOWCASE ITEMS (Vitrin / Ayrıcalıklar Kulübü)
create table if not exists public.showcase_items (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  seller_name text not null,
  image_url text not null,
  product_url text not null,
  discount_badge_text text not null default 'Flux Üyelerine Özel %10 İndirim',
  action_button_text text not null default 'Kodu Al ve Mağazaya Git',
  clipboard_code text not null default 'FLUX10',
  is_active boolean not null default true,
  order_index integer not null default 0,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.showcase_items enable row level security;

-- Anyone can read active showcase items
create policy "Public read active showcase items"
  on public.showcase_items
  for select
  using (is_active = true);

-- Only authenticated users / admins can insert or update (Depends on your admin role setup. We allow authenticated for now, but usually this is restricted to admins)
create policy "Authenticated users insert showcase items"
  on public.showcase_items
  for insert
  with check (auth.role() = 'authenticated');

create policy "Authenticated users update showcase items"
  on public.showcase_items
  for update
  using (auth.role() = 'authenticated')
  with check (auth.role() = 'authenticated');

-- INSERT MOCK DATA into showcase_items (Run this manually in Supabase SQL editor to populate)
/*
insert into public.showcase_items (title, seller_name, image_url, product_url, order_index)
values
  ('Tesla Model Y Premium Paspas', 'EV Aksesuar TR', 'https://images.unsplash.com/photo-1620891549027-942fdc95d3f5?auto=format&fit=crop&q=80&w=1200', 'https://google.com', 1),
  ('Togg T10X Karbon Detay Paketi', 'CustomWrap Studio', 'https://images.unsplash.com/photo-1550503673-aee3fc5cd1ad?auto=format&fit=crop&q=80&w=1200', 'https://google.com', 2),
  ('Taşınabilir 22kW Şarj İstasyonu', 'ChargeTech Türkiye', 'https://images.unsplash.com/photo-1593941707882-a5bba14938c7?auto=format&fit=crop&q=80&w=1200', 'https://google.com', 3);
*/
