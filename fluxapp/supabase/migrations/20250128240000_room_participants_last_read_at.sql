-- DM read indicators: add last_read_at to room_participants.
-- Some RPCs (e.g. get_rooms_with_counts) expect this column as rp.last_read_at.

alter table public.room_participants
  add column if not exists last_read_at timestamptz;

