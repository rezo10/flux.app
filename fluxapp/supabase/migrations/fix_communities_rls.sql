-- communities RLS: Yeni topluluk oluşturmaya izin ver
-- Supabase Dashboard -> SQL Editor -> Bu script'i çalıştır

-- Önce varsa eski politikaları kaldır (hata alırsan bu satırları atla)
DROP POLICY IF EXISTS "Allow insert communities" ON public.communities;
DROP POLICY IF EXISTS "Allow update communities" ON public.communities;

-- INSERT izni (yeni model tıklandığında community oluşturulur)
CREATE POLICY "Allow insert communities"
ON public.communities FOR INSERT
TO authenticated WITH CHECK (true);

-- Güncelleme izni
CREATE POLICY "Allow update communities"
ON public.communities FOR UPDATE
TO authenticated USING (true) WITH CHECK (true);
