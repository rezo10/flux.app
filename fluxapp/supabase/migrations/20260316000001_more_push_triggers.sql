-- =====================================================================
-- TRIGGER 4: Topluluk Sohbeti Yanıtı Push Bildirimi
-- messages tablosuna yeni satır geldiğinde (reply_to_message_id varsa)
-- orijinal mesajın sahibine notifications tablosuna kayıt atar.
-- =====================================================================

create or replace function public.fn_notify_community_reply()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  original_message_owner uuid;
begin
  -- Sadece bir mesaja yanıt ise tetikle
  if NEW.reply_to_message_id is null then
    return NEW;
  end if;

  -- Yanıtlanan mesajın sahibini bul
  select profile_id into original_message_owner
  from public.messages
  where id = NEW.reply_to_message_id;

  -- Sahibi bulunamazsa veya kendi mesajına yanıt verdiyse bildirim yok
  if original_message_owner is null or original_message_owner = NEW.profile_id then
    return NEW;
  end if;

  -- Notifications tablosuna kayıt ekle
  insert into public.notifications (user_id, event_type, payload)
  values (
    original_message_owner,
    'community_reply',
    jsonb_build_object(
      'community_id',        NEW.community_id,
      'category',            NEW.category,
      'message_id',          NEW.id,
      'reply_to_message_id', NEW.reply_to_message_id,
      'replier_id',          NEW.profile_id
    )
  );

  return NEW;
end;
$$;

-- Trigger: messages INSERT sonrası tetikle
drop trigger if exists trg_notify_community_reply on public.messages;

create trigger trg_notify_community_reply
  after insert on public.messages
  for each row
  execute function public.fn_notify_community_reply();


-- =====================================================================
-- TRIGGER 5: Destek Talebi Yanıtı Push Bildirimi
-- support_post_comments tablosuna yeni satır geldiğinde post sahibine
-- veya destek ekibine (watcherlara) bildirim gönderir.
-- =====================================================================

create or replace function public.fn_notify_support_comment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  ticket_owner_id uuid;
begin
  -- Bilet sahibini bul
  select profile_id into ticket_owner_id
  from public.support_posts
  where id = NEW.support_post_id;

  -- Kendi yorumu değilse bilet sahibine bildirim gönder
  if ticket_owner_id is not null and ticket_owner_id != NEW.profile_id then
    insert into public.notifications (user_id, event_type, payload)
    values (
      ticket_owner_id,
      'support_new_comment',
      jsonb_build_object(
        'community_id',    NEW.community_id,
        'support_post_id', NEW.support_post_id,
        'commenter_id',    NEW.profile_id
      )
    );
  end if;

  return NEW;
end;
$$;

-- Trigger: support_post_comments INSERT sonrası tetikle
drop trigger if exists trg_notify_support_comment on public.support_post_comments;

create trigger trg_notify_support_comment
  after insert on public.support_post_comments
  for each row
  execute function public.fn_notify_support_comment();
