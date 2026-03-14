CREATE OR REPLACE FUNCTION public.notify_support_new_ticket()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    watcher record;
BEGIN
    FOR watcher IN 
        SELECT profile_id 
        FROM public.support_watchers sw
        WHERE sw.community_id::text = NEW.community_id::text
          AND sw.profile_id::text != NEW.profile_id::text
    LOOP
        -- Burada notifications tablosuna ekleme yaparken "user_id" kullanıyorduk.
        -- "user_id" isimli bir kolon olmadığı için hata alınıyordu.
        -- Bunu "profile_id" olarak değiştirdik (veya notifications tablosuna göre hangisiyse).
        -- Supabase'de Notifications tablonuzda kullanıcıyı tutan sütunun isminin 'profile_id' olduğunu varsayıyoruz.
        INSERT INTO public.notifications (profile_id, event_type, payload)
        VALUES (
            watcher.profile_id,
            'support_new_ticket',
            jsonb_build_object(
                'support_post_id', NEW.id,
                'community_id', NEW.community_id,
                'owner_id', NEW.profile_id,
                'title', left(coalesce(NEW.title, ''), 120)
            )
        );
    END LOOP;
    RETURN NEW;
END;
$$;
