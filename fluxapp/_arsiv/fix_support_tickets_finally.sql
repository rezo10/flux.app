-- 1. support_post_comments tablosundaki user_id kolonunu profile_id yapalım
DO $$
BEGIN
  IF NOT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='profile_id') THEN
    IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='user_id') THEN
      ALTER TABLE public.support_post_comments RENAME COLUMN user_id TO profile_id;
    END IF;
  END IF;

  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='user_id') THEN
      UPDATE public.support_post_comments SET profile_id = user_id WHERE profile_id IS NULL AND user_id IS NOT NULL;
      ALTER TABLE public.support_post_comments DROP COLUMN user_id;
  END IF;

  -- 2. Eğer bir şekilde kolon post_id olarak kalmışsa, olması gerektiği gibi support_post_id yapalım
  IF NOT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='support_post_id') THEN
    IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='post_id') THEN
      ALTER TABLE public.support_post_comments RENAME COLUMN post_id TO support_post_id;
    END IF;
  END IF;
END $$;

-- 3. Eski Insert kuralı 'user_id' diye çalıştığı için onu temizleyip yenisini ekliyoruz
DROP POLICY IF EXISTS "Users insert support_post_comments" ON public.support_post_comments;
CREATE POLICY "Users insert support_post_comments" 
  ON public.support_post_comments 
  FOR INSERT 
  WITH CHECK (auth.uid() = profile_id);

-- 4. SCHEMA CACHE'i YENİLE! (PGRST204 hatasını çözen altın komut)
NOTIFY pgrst, 'reload schema';
