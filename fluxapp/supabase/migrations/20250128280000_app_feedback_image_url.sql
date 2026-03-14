-- Geri bildirime ekran görüntüsü ekleme desteği.

alter table public.app_feedback
  add column if not exists image_url text;
