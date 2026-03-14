-- Emoji reactions on messages (DM and community).
-- One row per (message_id, profile_id, emoji). Toggle = delete if exists, else insert.

create table if not exists public.message_reactions (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  emoji text not null,
  created_at timestamptz not null default timezone('utc'::text, now()),
  unique(message_id, profile_id, emoji)
);

create index if not exists idx_message_reactions_message_id
  on public.message_reactions (message_id);

alter table public.message_reactions enable row level security;

-- Read: user can see reactions on messages they can see (DM room participant or any community message)
create policy "Read message_reactions on visible messages"
  on public.message_reactions for select
  using (
    exists (
      select 1 from public.messages m
      where m.id = message_reactions.message_id
        and (
          (m.room_id is not null and exists (
            select 1 from public.room_participants rp
            where rp.room_id = m.room_id and rp.profile_id = auth.uid()
          ))
          or (m.community_id is not null)
        )
    )
  );

-- Insert: as self, on a message they can see
create policy "Insert own message_reactions"
  on public.message_reactions for insert
  with check (
    profile_id = auth.uid()
    and exists (
      select 1 from public.messages m
      where m.id = message_reactions.message_id
        and (
          (m.room_id is not null and exists (
            select 1 from public.room_participants rp
            where rp.room_id = m.room_id and rp.profile_id = auth.uid()
          ))
          or (m.community_id is not null)
        )
    )
  );

-- Delete: only own reactions
create policy "Delete own message_reactions"
  on public.message_reactions for delete
  using (profile_id = auth.uid());
