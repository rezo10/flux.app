-- KULLANICI ÜRETİMİ (mesajlar, gönderiler, yorumlar) verileri siler.
-- KULLANICILAR, ARAÇ MODELLERİ ve TOPLULUKLAR SİLİNMEZ.

DO $$
BEGIN
  -- 1. Beğenileri Temizle
  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='likes') THEN
    DELETE FROM public.likes;
  END IF;
  
  -- 2. Tartışma Yorumlarını Temizle
  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='comments') THEN
    DELETE FROM public.comments;
  END IF;
  
  -- 3. Ana Akış Gönderilerini (Tartışmaları) Temizle
  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='posts') THEN
    DELETE FROM public.posts;
  END IF;
  
  -- 4. Destek Talebi Yorumlarını Temizle
  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='support_post_comments') THEN
    DELETE FROM public.support_post_comments;
  END IF;
  
  -- 5. Destek Taleplerini Temizle
  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='support_posts') THEN
    DELETE FROM public.support_posts;
  END IF;
  
  -- 6. Topluluk Sohbetlerindeki Mesajları ve Reaksiyonları Temizle
  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='message_reactions') THEN
    DELETE FROM public.message_reactions;
  END IF;

  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='community_messages') THEN
    DELETE FROM public.community_messages;
  ELSIF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='messages') THEN
    -- Topluluk sohbetleri muhtemelen 'messages' tablosunda tutuluyor (isimden kaynaklı hata ihtimali için ikisini de kontrol ediyoruz)
    DELETE FROM public.messages;
  END IF;
  
  -- 7. Özel Mesajları (DM) ve Odaları Temizle
  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='dm_messages') THEN
    DELETE FROM public.dm_messages;
  END IF;

  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='room_participants') THEN
    DELETE FROM public.room_participants;
  END IF;

  IF EXISTS(SELECT 1 FROM information_schema.tables WHERE table_name='rooms') THEN
    DELETE FROM public.rooms;
  END IF;

END $$;
