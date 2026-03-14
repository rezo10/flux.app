-- RPC: Mevcut kullanıcı ile other_user_id arasındaki DM odasının id'sini döner (yoksa null).
-- room_participants tablosunda profile_id kullanılıyor (auth.uid() = profile id).
create or replace function public.get_dm_room_id(other_user_id uuid)
returns uuid
language sql
security definer
set search_path = public
as $$
  select r.id
  from public.rooms r
  join public.room_participants rp1 on rp1.room_id = r.id and rp1.profile_id = auth.uid()
  join public.room_participants rp2 on rp2.room_id = r.id and rp2.profile_id = other_user_id
  where r.is_group = false
  limit 1;
$$;
