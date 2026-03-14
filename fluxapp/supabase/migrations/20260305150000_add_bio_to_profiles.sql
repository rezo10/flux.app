-- Profiles tablosuna bio kolonu ekle
alter table public.profiles
  add column if not exists bio text;
