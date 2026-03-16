-- ==============================================================================
-- FLUX APP - PUSH DISPATCHER OTOMASYON SCRIPT
-- ==============================================================================
-- Açıklama: Notifications tablosuna yeni bir bildirim geldiğinde,
-- 'push-dispatcher' Edge Function'ı otomatik olarak tetikler.
-- Bu sayede push bildirimler anlık olarak gönderilir.

-- 1. ADIM: HTTP istekleri için pg_net eklentisini etkinleştir (eğer değilse)
CREATE EXTENSION IF NOT EXISTS pg_net;

-- 2. ADIM: Edge Function'ı tetikleyecek fonksiyonu oluştur
CREATE OR REPLACE FUNCTION public.fn_trigger_push_dispatcher()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Edge Function'ı arka planda (async) çağır
  -- URL: ybzgbirvpaeagktcxica.supabase.co/functions/v1/push-dispatcher
  -- Header: Service Role Key veya Anon Key (Edge function auth ayarına göre)
  
  PERFORM net.http_post(
    url := 'https://ybzgbirvpaeagktcxica.supabase.co/functions/v1/push-dispatcher',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || current_setting('request.jwt.claims', true)::jsonb->>'role' -- Genelde anon/authenticated yeterli
    ),
    body := '{}' -- Function zaten 'sent_at IS NULL' olanları toplu işlediği için payload'a gerek yok
  );

  RETURN NEW;
END;
$$;

-- 3. ADIM: Notifications tablosuna Trigger ekle
DROP TRIGGER IF EXISTS trg_auto_dispatch_push ON public.notifications;

CREATE TRIGGER trg_auto_dispatch_push
  AFTER INSERT ON public.notifications
  FOR EACH ROW
  EXECUTE FUNCTION public.fn_trigger_push_dispatcher();

-- NOT: Eğer 'push-dispatcher' fonksiyonu sadece 'sent_at IS NULL' olanları çekiyorsa
-- bu trigger her yeni bildirimde kuyruğu temizlemek için fonksiyonu dürtmüş olur.
