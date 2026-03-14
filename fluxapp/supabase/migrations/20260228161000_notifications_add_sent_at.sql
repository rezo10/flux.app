-- push-dispatcher Edge Function'ın beklediği sent_at ve error kolonlarını ekle
-- (Tablo zaten varsa sadece kolon eklenir, yoksa hata almaz)

alter table public.notifications
  add column if not exists sent_at  timestamptz,
  add column if not exists error    text;

-- push-dispatcher Service Role ile notifications tablosunu okur/günceller.
-- Service Role RLS bypass eder, bu yüzden ek policy gerekmez.
-- Ancak DB trigger'ları SECURITY DEFINER ile çalıştığından INSERT yetkisi gereklidir.

-- Trigger fonksiyonlarının notifications tablosuna insert yapmasına izin ver
drop policy if exists "Service role full access notifications" on public.notifications;
create policy "Service role full access notifications"
  on public.notifications
  using (true)
  with check (true);
