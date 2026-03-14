-- Uygulama geri bildirimi: kullanıcılar öneri/hata/diğer kategoride mesaj gönderebilir.

create table if not exists public.app_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  message text not null,
  category text not null default 'Diğer',
  created_at timestamptz not null default now()
);

alter table public.app_feedback enable row level security;

create policy "Users can insert own feedback"
  on public.app_feedback
  for insert
  to authenticated
  with check (auth.uid() = user_id);

-- Sadece kendi kayıtlarını okuyabilsin (opsiyonel; yönetim paneli ayrı yapılabilir).
create policy "Users can read own feedback"
  on public.app_feedback
  for select
  to authenticated
  using (auth.uid() = user_id);
