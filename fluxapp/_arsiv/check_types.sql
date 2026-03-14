-- Tüm tetikleyicilerde (trigger) ve ilgili tablolardaki veri tiplerini öğrenmek için
SELECT 
  table_name, 
  column_name, 
  data_type 
FROM information_schema.columns 
WHERE table_name IN ('support_watchers', 'support_posts') 
  AND column_name IN ('user_id', 'profile_id', 'owner_id');
