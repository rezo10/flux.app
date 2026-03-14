-- DM mesajları için messages tablosuna room_id ekle (varsa atla) ve RLS politikaları.
-- Topluluk sohbeti community_id ile, DM room_id ile çalışır.

-- room_id sütunu yoksa ekle (DM odası referansı)
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'messages' and column_name = 'room_id'
  ) then
    alter table public.messages add column room_id uuid references public.rooms (id) on delete cascade;
  end if;
end $$;

-- RLS zaten açıksa atla
alter table public.messages enable row level security;

-- DM mesajları: kullanıcı sadece katıldığı odaların mesajlarını okuyabilsin (room_participants.profile_id)
drop policy if exists "Users can read messages in DM rooms they participate in" on public.messages;
create policy "Users can read messages in DM rooms they participate in"
  on public.messages for select
  using (
    room_id is not null
    and exists (
      select 1 from public.room_participants rp
      where rp.room_id = messages.room_id and rp.profile_id = auth.uid()
    )
  );

-- DM mesajları: kullanıcı sadece katıldığı odalara mesaj ekleyebilsin, kendi profile_id ile
drop policy if exists "Users can insert messages in DM rooms they participate in" on public.messages;
create policy "Users can insert messages in DM rooms they participate in"
  on public.messages for insert
  with check (
    room_id is not null
    and profile_id = auth.uid()
    and exists (
      select 1 from public.room_participants rp
      where rp.room_id = messages.room_id and rp.profile_id = auth.uid()
    )
  );
