-- NOTIFICATIONS TABLE
-- Tablo zaten varsa atla, yoksa oluştur
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  event_type text not null,
  payload jsonb not null default '{}',
  is_read boolean not null default false,
  created_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.notifications enable row level security;

-- Policy'leri önce sil, sonra yeniden oluştur (idempotent)
drop policy if exists "Users read own notifications" on public.notifications;
drop policy if exists "Authenticated insert notifications" on public.notifications;
drop policy if exists "Users update own notifications" on public.notifications;

-- Kullanıcı sadece kendi bildirimlerini görebilir
create policy "Users read own notifications"
  on public.notifications for select
  using (auth.uid() = user_id);

-- Authenticated kullanıcılar bildirim ekleyebilir
create policy "Authenticated insert notifications"
  on public.notifications for insert
  with check (auth.role() = 'authenticated');

-- Kullanıcı sadece kendi bildirimlerini okundu işaretleyebilir
create policy "Users update own notifications"
  on public.notifications for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
