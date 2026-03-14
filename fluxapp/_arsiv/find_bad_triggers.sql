-- Bu script, Supabase veritabanında 'owner_id' ifadesi geçen ve trigger olarak kullanılan 
-- fonksiyonları bulup ekrana veya listeye getirir.
SELECT 
    proname AS fonksiyon_adi, 
    prosrc AS fonksiyon_icerigi
FROM pg_proc
WHERE prosrc ILIKE '%owner_id%' OR prosrc ILIKE '%user_id%';
