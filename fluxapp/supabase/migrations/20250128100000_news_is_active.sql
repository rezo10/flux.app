-- Add is_active to news for filtering visible items
alter table public.news
  add column if not exists is_active boolean not null default true;
