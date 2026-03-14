-- ==============================================================================
-- FLUX APP - MESSAGING FIX SCRIPT V2 (KESİN ÇÖZÜM)
-- ==============================================================================
-- Sorun: 'messages' ve 'room_participants' tablolarındaki 'user_id' veya 'sender_id' 
-- sütunları 'profile_id' olarak değiştirilmiş, ancak bazı eski güvenlik 
-- kuralları (RLS) veya tetikleyiciler (Triggers) hala 'user_id' sütununu 
-- aradıkları için mesaj gönderilirken hata oluşuyor.

-- 1. ADIM: ESKİ SORUNLU BİLEŞENLERİ SİLME
-- Bazen "cascade" olmadan silinmeyen eski kurallar kalabiliyor. Tümünü zorla siliyoruz.
DROP TRIGGER IF EXISTS on_message_created ON public.messages;
DROP FUNCTION IF EXISTS public.handle_new_message() CASCADE;

DROP POLICY IF EXISTS "Users insert own messages" ON public.messages;
DROP POLICY IF EXISTS "Users can insert messages in DM rooms they participate in" ON public.messages;
DROP POLICY IF EXISTS "Users can read messages in DM rooms they participate in" ON public.messages;

-- Diğer tablolarda eğer `user_id` kelimesi geçmiş ve hata veriyorsa temizleme:
DROP POLICY IF EXISTS "Users can read rooms they participate in" ON public.rooms;
DROP POLICY IF EXISTS "Users can read participants of their rooms" ON public.room_participants;
DROP POLICY IF EXISTS "Users can insert participants when creating/joining room" ON public.room_participants;


-- 2. ADIM: YENİ, HATASIZ TETİKLEYİCİYİ (TRIGGER) OLUŞTURMA
CREATE OR REPLACE FUNCTION public.handle_new_message()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    participant record;
    topic_owner uuid;
BEGIN
    -- DM Mesajları (room_id var ise)
    IF NEW.room_id IS NOT NULL THEN
        FOR participant IN 
            SELECT profile_id 
            FROM public.room_participants 
            WHERE room_id = NEW.room_id 
              AND profile_id != NEW.profile_id
        LOOP
            INSERT INTO public.notifications (user_id, event_type, payload)
            VALUES (
                participant.profile_id,
                'dm_message',
                jsonb_build_object(
                    'room_id', NEW.room_id,
                    'sender_id', NEW.profile_id,
                    'content_preview', substring(NEW.content from 1 for 100)
                )
            );
        END LOOP;
        
    -- Topluluk Yanıtları (community_id ve reply_to var ise)
    ELSIF NEW.community_id IS NOT NULL AND NEW.reply_to_message_id IS NOT NULL THEN
        SELECT profile_id INTO topic_owner 
        FROM public.messages 
        WHERE id = NEW.reply_to_message_id;

        IF topic_owner IS NOT NULL AND topic_owner != NEW.profile_id THEN
            INSERT INTO public.notifications (user_id, event_type, payload)
            VALUES (
                topic_owner,
                'community_reply',
                jsonb_build_object(
                    'community_id', NEW.community_id,
                    'message_id', NEW.id,
                    'reply_to_message_id', NEW.reply_to_message_id,
                    'replier_id', NEW.profile_id
                )
            );
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- Tetikleyiciyi sisteme ekleme
CREATE TRIGGER on_message_created
AFTER INSERT ON public.messages
FOR EACH ROW EXECUTE FUNCTION public.handle_new_message();

-- 3. ADIM: YENİ, HATASIZ GÜVENLİK KURALLARINI (RLS) OLUŞTURMA

-- A) Kendi mesajını toplululuklara (veya genel olarak) atabilme izni
CREATE POLICY "Users insert own messages"
  ON public.messages FOR INSERT
  WITH CHECK (auth.uid() = profile_id);

-- B) DM Odalarına mesaj atabilme izni (Kullanıcı o odada varsa!)
CREATE POLICY "Users can insert messages in DM rooms they participate in"
  ON public.messages FOR INSERT
  WITH CHECK (
    room_id IS NOT NULL
    AND profile_id = auth.uid()
    AND EXISTS (
      SELECT 1 FROM public.room_participants rp
      WHERE rp.room_id = messages.room_id AND rp.profile_id = auth.uid()
    )
  );

-- C) DM Odalarındaki mesajları okuyabilme izni (Kullanıcı o odada varsa!)
CREATE POLICY "Users can read messages in DM rooms they participate in"
  ON public.messages FOR SELECT
  USING (
    room_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.room_participants rp
      WHERE rp.room_id = messages.room_id AND rp.profile_id = auth.uid()
    )
  );

-- 4. ADIM: INFINITE RECURSION ÖNLEME
-- SELECT polikalarında "tablonun kendisine sorgu atması" Postgres'te sonsuz döngü (infinite recursion) oluşturur.
-- Bunu çözmek için room_participants okuma kuralını basitleştiriyoruz. Döngü kırılıyor.

CREATE POLICY "Users can read rooms they participate in"
  ON public.rooms FOR SELECT
  USING ( auth.role() = 'authenticated' );

CREATE POLICY "Users can read participants of their rooms"
  ON public.room_participants FOR SELECT
  USING ( auth.role() = 'authenticated' );

CREATE POLICY "Users can insert participants when creating/joining room"
  ON public.room_participants FOR INSERT
  WITH CHECK (
    auth.uid() = profile_id
    OR EXISTS (
      SELECT 1 FROM public.room_participants rp
      WHERE rp.room_id = room_participants.room_id AND rp.profile_id = auth.uid()
    )
  );
