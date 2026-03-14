-- =====================================================================
-- TRIGGER 1: DM Push Bildirimi
-- messages tablosuna yeni satır geldiğinde (room_id IS NOT NULL ise DM)
-- odadaki diğer katılımcılara notifications tablosuna kayıt atar.
-- =====================================================================

create or replace function public.fn_notify_dm_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  recipient_id uuid;
begin
  -- Sadece DM mesajları (room_id var, community_id yok)
  if NEW.room_id is null then
    return NEW;
  end if;

  -- Bu odadaki tüm katılımcılara bildirim gönder (gönderen hariç)
  for recipient_id in
    select rp.profile_id
    from public.room_participants rp
    where rp.room_id = NEW.room_id
      and rp.profile_id != NEW.profile_id  -- göndereni hariç tut
  loop
    insert into public.notifications (user_id, event_type, payload)
    values (
      recipient_id,
      'dm_message',
      jsonb_build_object(
        'room_id',        NEW.room_id,
        'sender_id',      NEW.profile_id,
        'content_preview', left(coalesce(NEW.content, ''), 100)
      )
    );
  end loop;

  return NEW;
end;
$$;

-- Trigger: messages INSERT sonrası tetikle
drop trigger if exists trg_notify_dm_message on public.messages;

create trigger trg_notify_dm_message
  after insert on public.messages
  for each row
  execute function public.fn_notify_dm_message();


-- =====================================================================
-- TRIGGER 2: Post Yorumu Push Bildirimi
-- comments tablosuna yeni satır geldiğinde post sahibine bildirim gönder.
-- =====================================================================

create or replace function public.fn_notify_post_comment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  post_owner_id uuid;
  current_comment_count int;
begin
  -- Post sahibini bul
  select p.user_id into post_owner_id
  from public.posts p
  where p.id = NEW.post_id;

  -- Post bulunamazsa veya kendi postuna yorum yaptıysa bildirim yok
  if post_owner_id is null or post_owner_id = NEW.profile_id then
    return NEW;
  end if;

  -- Yorum sayısını al
  select count(*) into current_comment_count
  from public.comments c
  where c.post_id = NEW.post_id;

  -- Notifications tablosuna kayıt ekle
  insert into public.notifications (user_id, event_type, payload)
  values (
    post_owner_id,
    'post_comment_batch',
    jsonb_build_object(
      'post_id',       NEW.post_id,
      'commenter_id',  NEW.profile_id,
      'comment_count', current_comment_count
    )
  );

  return NEW;
end;
$$;

-- Trigger: comments INSERT sonrası tetikle
drop trigger if exists trg_notify_post_comment on public.comments;

create trigger trg_notify_post_comment
  after insert on public.comments
  for each row
  execute function public.fn_notify_post_comment();


-- =====================================================================
-- TRIGGER 3: Haber Yayınlandı Push Bildirimi
-- news tablosuna yeni satır eklendiğinde veya is_active = true yapıldığında
-- FCM tokenı olan tüm kullanıcılara bildirim gönder.
-- =====================================================================

create or replace function public.fn_notify_news_published()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  target_user_id uuid;
begin
  -- Sadece aktif haberler için tetikle
  if NEW.is_active is not true then
    return NEW;
  end if;

  -- UPDATE ise: sadece is_active false->true geçişinde tetikle
  if TG_OP = 'UPDATE' then
    if OLD.is_active = true then
      return NEW;  -- zaten aktifti, tekrar gönderme
    end if;
  end if;

  -- FCM tokeni olan tüm kullanıcılara bildirim gönder
  for target_user_id in
    select distinct user_id
    from public.user_fcm_tokens
  loop
    insert into public.notifications (user_id, event_type, payload)
    values (
      target_user_id,
      'news_published',
      jsonb_build_object(
        'news_id', NEW.id,
        'title',   coalesce(NEW.title, '')
      )
    );
  end loop;

  return NEW;
end;
$$;

-- Trigger: news INSERT ve UPDATE sonrası tetikle
drop trigger if exists trg_notify_news_published on public.news;

create trigger trg_notify_news_published
  after insert or update of is_active on public.news
  for each row
  execute function public.fn_notify_news_published();
