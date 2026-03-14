-- Post şikayetleri için user_reports tablosuna reported_post_id ekle.
-- Profil şikayetlerinde reported_user_id kullanılır; post şikayetlerinde reported_post_id.
alter table public.user_reports
  add column if not exists reported_post_id uuid references public.posts (id) on delete set null;
