-- showcase_items tablosuna category kolonu ekle
-- Filtre çipleri (Aksesuar, Enerji & Şarj, Sigorta & Finans) için gerekli

alter table public.showcase_items
  add column if not exists category text not null default 'Aksesuar';
