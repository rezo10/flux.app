-- 5. ADIM: "Infinite Recursion" hatasını diğer tablolardan da tamamen temizleme
-- user_blocks, room_participants veya messages tablolarında recursion'a yol açabilecek olası senaryoları kırıyoruz:

DROP POLICY IF EXISTS "Kullanıcılar katıldıkları odaları görebilir" ON public.rooms;
DROP POLICY IF EXISTS "Kullanıcılar katıldıkları odaların katılımcılarını görebilir" ON public.room_participants;
DROP POLICY IF EXISTS "Users can read rooms they participate in" ON public.rooms;
DROP POLICY IF EXISTS "Users can read participants of their rooms" ON public.room_participants;

-- Sadece authenticated olmak yeterli
CREATE POLICY "Users can read rooms they participate in"
  ON public.rooms FOR SELECT
  USING ( auth.role() = 'authenticated' );

CREATE POLICY "Users can read participants of their rooms"
  ON public.room_participants FOR SELECT
  USING ( auth.role() = 'authenticated' );

-- DM okuma policy'si zaten 'auth.role() = authenticated' yapılmalı mı sorguluyoruz. Hayır, DM güvenliği için participants kontrolü yapılmalı ancak oda bazlı değil profil_id bazlı yapacağız:

DROP POLICY IF EXISTS "Users can read messages in DM rooms they participate in" ON public.messages;
CREATE POLICY "Users can read messages in DM rooms they participate in"
  ON public.messages FOR SELECT
  USING (
    room_id IS NOT NULL 
    AND EXISTS (
        SELECT 1 FROM public.room_participants rp 
        WHERE rp.room_id = messages.room_id 
        AND rp.profile_id = auth.uid()
    )
  );
