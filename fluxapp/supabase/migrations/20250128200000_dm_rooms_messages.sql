-- DM: rooms, room_participants, dm_messages
-- 1-on-1 chats: find or create room, then open DirectChatPage.

-- ROOMS (group or DM)
create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  is_group boolean not null default false,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.rooms enable row level security;

create policy "Users can read rooms they participate in"
  on public.rooms for select
  using (
    exists (
      select 1 from public.room_participants rp
      where rp.room_id = rooms.id and rp.user_id = auth.uid()
    )
  );

create policy "Authenticated users can insert rooms"
  on public.rooms for insert
  with check (auth.role() = 'authenticated');

-- ROOM_PARTICIPANTS
create table if not exists public.room_participants (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default timezone('utc'::text, now()),
  unique(room_id, user_id)
);

alter table public.room_participants enable row level security;

create policy "Users can read participants of their rooms"
  on public.room_participants for select
  using (
    exists (
      select 1 from public.room_participants rp2
      where rp2.room_id = room_participants.room_id and rp2.user_id = auth.uid()
    )
  );

-- Allow adding self, or adding another user to a room where current user is already a participant (DM creation)
create policy "Users can insert participants when creating/joining room"
  on public.room_participants for insert
  with check (
    auth.uid() = user_id
    or exists (
      select 1 from public.room_participants rp
      where rp.room_id = room_participants.room_id and rp.user_id = auth.uid()
    )
  );

-- DM_MESSAGES (1-on-1 room messages)
create table if not exists public.dm_messages (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  content text not null,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.dm_messages enable row level security;

create policy "Users can read dm_messages in rooms they participate in"
  on public.dm_messages for select
  using (
    exists (
      select 1 from public.room_participants rp
      where rp.room_id = dm_messages.room_id and rp.user_id = auth.uid()
    )
  );

create policy "Users can insert dm_messages as themselves in their rooms"
  on public.dm_messages for insert
  with check (
    auth.uid() = sender_id
    and exists (
      select 1 from public.room_participants rp
      where rp.room_id = dm_messages.room_id and rp.user_id = auth.uid()
    )
  );

create policy "Users can update own dm_messages"
  on public.dm_messages for update
  using (auth.uid() = sender_id)
  with check (auth.uid() = sender_id);

create policy "Users can delete own dm_messages"
  on public.dm_messages for delete
  using (auth.uid() = sender_id);
