-- ==============================================================================
-- FLUX APP - DM SOHBETLERİ OKUNMAMIŞ MESAJ VE GÖRÜNTÜLEME DÜZELTMESİ
-- ==============================================================================
-- Açıklama: get_my_dms fonksiyonunda user_id kalıntısı kalmış veya 
-- sıfırdan ve tamamen profile_id bazlı çalışacak şekilde günceller.

DROP FUNCTION IF EXISTS public.get_my_dms();

CREATE OR REPLACE FUNCTION public.get_my_dms()
RETURNS TABLE (
    room_id uuid,
    other_user_id uuid,
    name text,
    image_url text,
    last_message text,
    last_message_at timestamptz,
    unread_count bigint
) 
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    RETURN QUERY
    WITH my_rooms AS (
        -- Benim bulunduğum odalar
        SELECT rp.room_id, rp.last_read_at
        FROM public.room_participants rp
        WHERE rp.profile_id = auth.uid()
    ),
    room_others AS (
        -- Bu odalardaki diğer kişi(ler) (Karşı taraf)
        SELECT 
            mr.room_id, 
            mr.last_read_at,
            rp.profile_id AS other_user_id
        FROM my_rooms mr
        JOIN public.room_participants rp ON mr.room_id = rp.room_id
        WHERE rp.profile_id != auth.uid()
    ),
    last_msgs AS (
        -- Her odanın son mesajı ve okunmamış (unread) mesaj sayısı
        SELECT 
            m.room_id,
            MAX(m.created_at) AS max_time,
            COUNT(m.id) FILTER (
                WHERE m.profile_id != auth.uid() 
                AND (ro.last_read_at IS NULL OR m.created_at > ro.last_read_at)
            ) AS unread_cnt
        FROM public.messages m
        JOIN room_others ro ON m.room_id = ro.room_id
        WHERE m.room_id IS NOT NULL
        GROUP BY m.room_id, ro.last_read_at
    )
    SELECT 
        ro.room_id,
        ro.other_user_id,
        -- Öncelik sırasına göre karşı tarafın ismini al (nickname -> username -> full_name -> Kullanıcı)
        COALESCE(p.nickname, p.username, p.full_name, 'Kullanıcı') AS name,
        p.avatar_url AS image_url,
        m.content AS last_message,
        lm.max_time AS last_message_at,
        lm.unread_cnt AS unread_count
    FROM room_others ro
    JOIN public.profiles p ON p.id = ro.other_user_id
    JOIN last_msgs lm ON lm.room_id = ro.room_id
    -- Sadece o odanın en son mesajını seç
    JOIN public.messages m ON m.room_id = lm.room_id AND m.created_at = lm.max_time
    ORDER BY lm.max_time DESC;
END;
$$;
