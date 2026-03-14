-- ==============================================================================
-- FLUX APP - SUPABASE FUNCTIONS & TRIGGERS TEMİZLİK VE DÜZELTME SCRİPTİ
-- ==============================================================================
-- Açıklama: Mesaj gönderilirken alınan 'column user_id does not exist' hatasını
-- çözmek için eski, hatalı ve gereksiz tüm tetikleyici/fonksiyonları siler ve 
-- yerine 'profile_id' kullanan tek, temiz ve sorunsuz bir tetikleyici oluşturur.

-- 1. ADIM: messages TABLOSUNDAKİ TÜM ESKİ TETİKLEYİCİLERİ (TRIGGERS) KALDIR
DROP TRIGGER IF EXISTS on_message_created ON public.messages;
DROP TRIGGER IF EXISTS on_new_message_created ON public.messages;
DROP TRIGGER IF EXISTS on_new_message_notify_trigger ON public.messages;
DROP TRIGGER IF EXISTS notify_dm_message_trigger ON public.messages;
DROP TRIGGER IF EXISTS notify_community_reply_trigger ON public.messages;

-- 2. ADIM: "user_id" ARAYAN HATALI FONKSİYONLARI (FUNCTIONS) SİL
DROP FUNCTION IF EXISTS public.handle_new_message() CASCADE;
DROP FUNCTION IF EXISTS public.notify_dm_message() CASCADE;
DROP FUNCTION IF EXISTS public.on_new_message_notify() CASCADE;
DROP FUNCTION IF EXISTS public.notify_community_reply() CASCADE;
DROP FUNCTION IF EXISTS public.on_community_reply_notify() CASCADE;


-- 3. ADIM: SADECE TEK BİR TANE TEMİZ VE DOĞRU ÇALIŞAN BİLDİRİM FONKSİYONU OLUŞTUR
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
    -- DİKKAT: NEW.user_id yerine BİZZAT NEW.profile_id KULLANILMIŞTIR!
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
        
    -- Topluluk Yanıtları (community_id ve reply_to_message_id var ise)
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


-- 4. ADIM: YENİ, TERTEMİZ TETİKLEYİCİYİ messages TABLOSUNA BAĞLA
CREATE TRIGGER on_message_created
AFTER INSERT ON public.messages
FOR EACH ROW EXECUTE FUNCTION public.handle_new_message();

-- İŞLEM TAMAM!
