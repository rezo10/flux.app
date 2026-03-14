-- Add message_type to messages (text | image).
-- For image messages, content holds the image URL.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'messages' and column_name = 'message_type'
  ) then
    alter table public.messages add column message_type text not null default 'text';
  end if;
end $$;

-- Storage: allow uploads/reads for chat_uploads (create bucket "chat_uploads" in Dashboard if needed).
drop policy if exists "Authenticated can upload chat images" on storage.objects;
create policy "Authenticated can upload chat images"
on storage.objects for insert to authenticated
with check (bucket_id = 'chat_uploads');

drop policy if exists "Public read chat uploads" on storage.objects;
create policy "Public read chat uploads"
on storage.objects for select to anon
using (bucket_id = 'chat_uploads');
