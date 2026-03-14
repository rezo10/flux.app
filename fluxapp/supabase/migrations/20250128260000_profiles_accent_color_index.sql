-- Kullanıcı renk ataması: kayıt sırasına göre 0-5 (arka arkaya 6 üye farklı renk).
-- Flutter tarafında FluxColors.accentColorFromIndex(accent_color_index) kullanılır.

alter table public.profiles
  add column if not exists accent_color_index smallint not null default 0;

create sequence if not exists public.profile_accent_seq;

-- Mevcut üyelere sırayla 0,1,2,3,4,5,0,1,... ata (id sırasına göre).
with numbered as (
  select id, (row_number() over (order by id) - 1) % 6 as idx
  from public.profiles
)
update public.profiles p
set accent_color_index = numbered.idx::smallint
from numbered
where p.id = numbered.id;

-- Yeni kayıt: sıradaki rengi ver (trigger).
create or replace function public.set_profile_accent_color_index()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.accent_color_index := (nextval('profile_accent_seq') - 1) % 6;
  return new;
end;
$$;

drop trigger if exists set_profile_accent_color_index_trigger on public.profiles;
create trigger set_profile_accent_color_index_trigger
  before insert on public.profiles
  for each row
  execute function public.set_profile_accent_color_index();
