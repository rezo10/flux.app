DO $$
BEGIN
  -- 1. support_posts: Eğer profile_id yoksa, direkt owner_id'yi veya user_id'yi profile_id yap.
  -- Ama profile_id zaten oluşmuşsa (örneğin az önceki scriptin yarısında hata aldıysan),
  -- owner_id ve user_id'deki verileri profile_id'ye taşıyıp eski sütunları sileceğiz.

  -- support_posts tablosunda var olan profil kimlik sütunlarını kontrol et
  IF NOT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_posts' AND column_name='profile_id') THEN
    -- Eğer hiç profile_id yoksa, önce owner_id yi çevirmeyi deneyelim:
    IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_posts' AND column_name='owner_id') THEN
      ALTER TABLE public.support_posts RENAME COLUMN owner_id TO profile_id;
    ELSIF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_posts' AND column_name='user_id') THEN
      ALTER TABLE public.support_posts RENAME COLUMN user_id TO profile_id;
    ELSE
      -- İkisi de yok ve profile_id de yoksa manuel ekleyelim.
      ALTER TABLE public.support_posts ADD COLUMN profile_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE;
    END IF;
  END IF;

  -- Bu aşamada artık support_posts'da "profile_id" diye bir sütun kesin var.
  -- Şimdi eğer hala owner_id veya user_id varsa, içindeki verileri profile_id'ye aktaralım ve silelim.
  
  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_posts' AND column_name='owner_id') THEN
    UPDATE public.support_posts SET profile_id = owner_id WHERE profile_id IS NULL AND owner_id IS NOT NULL;
    ALTER TABLE public.support_posts DROP COLUMN owner_id;
  END IF;

  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_posts' AND column_name='user_id') THEN
    UPDATE public.support_posts SET profile_id = user_id WHERE profile_id IS NULL AND user_id IS NOT NULL;
    ALTER TABLE public.support_posts DROP COLUMN user_id;
  END IF;
  
  -- Sütun NULL kalmasın istiyorsanız (eğer veritabanındaki tüm satırlar dolduysa):
  -- ALTER TABLE public.support_posts ALTER COLUMN profile_id SET NOT NULL;

  -- 2. Aynı işlemi support_post_comments için yapalım
  IF NOT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='profile_id') THEN
    IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='user_id') THEN
      ALTER TABLE public.support_post_comments RENAME COLUMN user_id TO profile_id;
    ELSIF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='owner_id') THEN
      ALTER TABLE public.support_post_comments RENAME COLUMN owner_id TO profile_id;
    ELSE
      ALTER TABLE public.support_post_comments ADD COLUMN profile_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE;
    END IF;
  END IF;

  -- Eğer owner_id veya user_id fazlalık olarak varsa kopyala ve sil
  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='user_id') THEN
    UPDATE public.support_post_comments SET profile_id = user_id WHERE profile_id IS NULL AND user_id IS NOT NULL;
    ALTER TABLE public.support_post_comments DROP COLUMN user_id;
  END IF;

  IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_name='support_post_comments' AND column_name='owner_id') THEN
    UPDATE public.support_post_comments SET profile_id = owner_id WHERE profile_id IS NULL AND owner_id IS NOT NULL;
    ALTER TABLE public.support_post_comments DROP COLUMN owner_id;
  END IF;

END $$;
