-- Enforce daily forum-topic limit at DB layer (server-side).
-- This protects against client bypass and keeps behavior consistent.

create or replace function public.can_create_daily_topic(
  p_user_id uuid,
  p_daily_limit integer default 3
)
returns boolean
language sql
security definer
set search_path = public
as $$
  with bounds as (
    select
      (date_trunc('day', timezone('Europe/Istanbul', now())) at time zone 'Europe/Istanbul') as start_utc,
      ((date_trunc('day', timezone('Europe/Istanbul', now())) + interval '1 day') at time zone 'Europe/Istanbul') as end_utc
  )
  select
    case
      when p_user_id is null then false
      else (
        select count(*) < greatest(coalesce(p_daily_limit, 3), 1)
        from public.posts p, bounds b
        where p.user_id = p_user_id
          and p.created_at >= b.start_utc
          and p.created_at < b.end_utc
      )
    end;
$$;

-- Tighten direct client inserts too, so daily limit is always enforced.
drop policy if exists "Users insert own posts" on public.posts;
create policy "Users insert own posts"
  on public.posts
  for insert
  with check (
    auth.uid() = user_id
    and public.can_create_daily_topic(auth.uid(), 3)
  );

create or replace function public.create_forum_topic(
  p_title text,
  p_body text default null,
  p_image_url text default null,
  p_daily_limit integer default 3
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_title text := nullif(trim(coalesce(p_title, '')), '');
  v_body text := nullif(trim(coalesce(p_body, '')), '');
  v_image_url text := nullif(trim(coalesce(p_image_url, '')), '');
  v_daily_limit integer := greatest(coalesce(p_daily_limit, 3), 1);
  v_start_utc timestamptz;
  v_end_utc timestamptz;
  v_count integer := 0;
  v_content text;
  v_post_id uuid;
  v_has_type boolean;
  v_has_title boolean;
  v_has_image_url boolean;
  v_sql text;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = 'P0001';
  end if;

  if v_title is null then
    raise exception 'TITLE_REQUIRED' using errcode = 'P0001';
  end if;

  if char_length(v_title) > 80 then
    raise exception 'TITLE_TOO_LONG' using errcode = 'P0001';
  end if;

  if v_body is not null and char_length(v_body) > 1500 then
    raise exception 'BODY_TOO_LONG' using errcode = 'P0001';
  end if;

  v_start_utc := (date_trunc('day', timezone('Europe/Istanbul', now())) at time zone 'Europe/Istanbul');
  v_end_utc := ((date_trunc('day', timezone('Europe/Istanbul', now())) + interval '1 day') at time zone 'Europe/Istanbul');

  select count(*)
    into v_count
    from public.posts
   where user_id = v_uid
     and created_at >= v_start_utc
     and created_at < v_end_utc;

  if v_count >= v_daily_limit then
    raise exception 'DAILY_TOPIC_LIMIT_REACHED' using errcode = 'P0001';
  end if;

  v_content := case
    when v_body is null then format('# %s', v_title)
    else format('# %s\n\n%s', v_title, v_body)
  end;

  select exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'posts'
      and column_name = 'type'
  ) into v_has_type;

  select exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'posts'
      and column_name = 'title'
  ) into v_has_title;

  select exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'posts'
      and column_name = 'image_url'
  ) into v_has_image_url;

  v_sql := 'insert into public.posts (user_id, content';
  if v_has_type then
    v_sql := v_sql || ', type';
  end if;
  if v_has_title then
    v_sql := v_sql || ', title';
  end if;
  if v_has_image_url then
    v_sql := v_sql || ', image_url';
  end if;
  v_sql := v_sql || ') values ($1, $2';
  if v_has_type then
    v_sql := v_sql || ', $3';
  end if;
  if v_has_title then
    v_sql := v_sql || ', $4';
  end if;
  if v_has_image_url then
    v_sql := v_sql || ', $5';
  end if;
  v_sql := v_sql || ') returning id';

  execute v_sql
     into v_post_id
    using v_uid, v_content, 'quick', v_title, v_image_url;

  return v_post_id;
end;
$$;

revoke all on function public.can_create_daily_topic(uuid, integer) from public;
grant execute on function public.can_create_daily_topic(uuid, integer) to authenticated;

revoke all on function public.create_forum_topic(text, text, text, integer) from public;
grant execute on function public.create_forum_topic(text, text, text, integer) to authenticated;
