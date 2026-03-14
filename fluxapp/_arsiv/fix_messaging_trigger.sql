-- ==============================================================================
-- FLUX APP - MESSAGING FIX SCRIPT
-- ==============================================================================
-- Sorun: 'messages' tablosuna kayıt eklenirken (DM veya Topluluk mesajı), 
-- push bildirimleri (push notifications) için yazılan trigger veya RLS policy
-- tablodaki 'profile_id' sütunu yerine yanlışlıkla 'user_id' sütununu çağırıyor.
-- Bu nedenle tablo "column user_id does not exist" hatası fırlatıyor ve
-- mesaj gönderilemiyor.

-- ÇÖZÜM: 'messages' tablosu üzerindeki trigger fonksiyonlarını 'profile_id'
-- kullanacak şekilde güncelliyoruz.

-- 1) Bildirim (Notification) Trigger Fonksiyonunu Güncelleme
-- (Bu fonksiyon push notification ayarlarında oluşturulmuştu)
CREATE OR REPLACE FUNCTION public.handle_new_message()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    participant record;
    topic_owner uuid;
BEGIN
    -- 1) DM MESSAGES (Eğer mesaj bir DM ise ve room_id varsa)
    IF NEW.room_id IS NOT NULL THEN
        -- Odanın diğer katılımcılarını bul ve onlara bildirim gönder
        FOR participant IN 
            SELECT profile_id 
            FROM room_participants 
            WHERE room_id = NEW.room_id 
              AND profile_id != NEW.profile_id
        LOOP
            INSERT INTO notifications (user_id, event_type, payload)
            VALUES (
                participant.profile_id,
                'dm_message',
                jsonb_build_object(
                    'room_id', NEW.room_id,
                    'sender_id', NEW.profile_id, -- DÜZELTME: NEW.profile_id
                    'content_preview', substring(NEW.content from 1 for 100)
                )
            );
        END LOOP;
        
    -- 2) COMMUNITY REPLIES (Eğer mesaj bir topluluk kanalına atılmış bir yanıtsa)
    ELSIF NEW.community_id IS NOT NULL AND NEW.reply_to_message_id IS NOT NULL THEN
        -- Yanıtlanan mesajı okuyarak sahibini bulalım
        SELECT profile_id INTO topic_owner 
        FROM messages 
        WHERE id = NEW.reply_to_message_id;

        -- Mesajın sahibi yanıt veren kişi değilse bildirim at
        IF topic_owner IS NOT NULL AND topic_owner != NEW.profile_id THEN -- DÜZELTME: NEW.profile_id
            INSERT INTO notifications (user_id, event_type, payload)
            VALUES (
                topic_owner,
                'community_reply',
                jsonb_build_object(
                    'community_id', NEW.community_id,
                    'message_id', NEW.id,
                    'reply_to_message_id', NEW.reply_to_message_id,
                    'replier_id', NEW.profile_id -- DÜZELTME: NEW.profile_id
                )
            );
        END IF;
    END IF;

    RETURN NEW;
END;
$$;


-- 2) DM Mesajları İçin RLS Policy Güncellemesi
DROP POLICY IF EXISTS "Users can insert messages in DM rooms they participate in" ON public.messages;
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

-- Hatanın temelli çözüldüğünden emin olmak için genel INSERT policy'sini de kontrol edelim:
DROP POLICY IF EXISTS "Users insert own messages" ON public.messages;
CREATE POLICY "Users insert own messages"
  ON public.messages
  FOR INSERT
  WITH CHECK (auth.uid() = profile_id); -- 'user_id' VEYA 'sender_id' DEĞİL
