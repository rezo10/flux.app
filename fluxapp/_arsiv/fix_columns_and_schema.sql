-- 1. Yorumlar (comments) tablosundaki user_id'yi profile_id yapalım
DO $$
BEGIN
  IF NOT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='comments' AND column_name='profile_id') THEN
    IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='comments' AND column_name='user_id') THEN
      ALTER TABLE public.comments RENAME COLUMN user_id TO profile_id;
    END IF;
  END IF;

  -- 2. Eğer birden fazla profile_id sütunu benzeri bir durum olmadığından emin olmak için
  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='comments' AND column_name='user_id') THEN
      UPDATE public.comments SET profile_id = user_id WHERE profile_id IS NULL AND user_id IS NOT NULL;
      ALTER TABLE public.comments DROP COLUMN user_id;
  END IF;
END $$;

-- 3. SCHEMA CACHE'i YENİLE! (PGRST204 hatasını çözmek için çok kritik)
NOTIFY pgrst, 'reload schema';
