-- Ensure deleting users from auth.users always works.
-- This migration converts ALL foreign keys referencing auth.users(id)
-- to ON DELETE CASCADE if they are currently NO ACTION / RESTRICT / etc.

do $$
declare
  r record;
  update_rule text;
begin
  for r in
    select
      c.oid as constraint_oid,
      ns.nspname as schema_name,
      tbl.relname as table_name,
      c.conname as constraint_name,
      c.confupdtype as confupdtype,
      c.confdeltype as confdeltype,
      string_agg(quote_ident(src_att.attname), ', ' order by ord.idx) as source_columns,
      string_agg(quote_ident(ref_att.attname), ', ' order by ord.idx) as ref_columns
    from pg_constraint c
    join pg_class tbl
      on tbl.oid = c.conrelid
    join pg_namespace ns
      on ns.oid = tbl.relnamespace
    join lateral unnest(c.conkey) with ordinality ord(attnum, idx)
      on true
    join pg_attribute src_att
      on src_att.attrelid = c.conrelid
     and src_att.attnum = ord.attnum
    join pg_attribute ref_att
      on ref_att.attrelid = c.confrelid
     and ref_att.attnum = c.confkey[ord.idx]
    where c.contype = 'f'
      and c.confrelid = 'auth.users'::regclass
    group by
      c.oid, ns.nspname, tbl.relname, c.conname, c.confupdtype, c.confdeltype
  loop
    -- already cascade -> skip
    if r.confdeltype = 'c' then
      continue;
    end if;

    update_rule :=
      case r.confupdtype
        when 'c' then ' on update cascade'
        when 'n' then ' on update set null'
        when 'd' then ' on update set default'
        when 'r' then ' on update restrict'
        else '' -- no action
      end;

    execute format(
      'alter table %I.%I drop constraint %I',
      r.schema_name,
      r.table_name,
      r.constraint_name
    );

    execute format(
      'alter table %I.%I add constraint %I foreign key (%s) references auth.users (%s) on delete cascade%s',
      r.schema_name,
      r.table_name,
      r.constraint_name,
      r.source_columns,
      r.ref_columns,
      update_rule
    );
  end loop;
end $$;

