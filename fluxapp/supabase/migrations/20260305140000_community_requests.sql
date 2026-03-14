-- ====================================================
-- community_requests tablosu
-- Kullanıcıların yeni marka veya model talebi göndermesi
-- ====================================================

create table if not exists public.community_requests (
    id           uuid default gen_random_uuid() primary key,
    user_id      uuid references auth.users(id) on delete cascade not null,
    request_type text not null check (request_type in ('brand', 'model')),
    brand_name   text,
    model_name   text,
    status       text not null default 'pending'
                    check (status in ('pending', 'approved', 'rejected')),
    created_at   timestamptz default now() not null
);

-- Row Level Security
alter table public.community_requests enable row level security;

-- Giriş yapmış kullanıcı kendi talebini ekleyebilir
create policy "Users can insert own requests"
on public.community_requests for insert
to authenticated
with check (auth.uid() = user_id);

-- Giriş yapmış kullanıcı sadece kendi taleplerini görebilir
create policy "Users can view own requests"
on public.community_requests for select
to authenticated
using (auth.uid() = user_id);
