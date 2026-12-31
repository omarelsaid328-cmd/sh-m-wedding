-- ============================================================
--  wedding site — database setup
--  project: ntcfbjarjndvmyazpdad  (paste whole file in SQL editor, run once)
--  what it does: guests can only INSERT. Nobody — not even the
--  guests' own key — can read the words until reveal_at passes.
--  The words come out only through a security-definer function
--  that checks the clock itself.
-- ============================================================

-- 1) the notes
create table if not exists public.wedding_notes (
  id         uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  name       text not null check (char_length(btrim(name)) between 1 and 40),
  body       text not null check (char_length(btrim(body)) between 1 and 400)
);

-- 2) one settings row: when the house opens
create table if not exists public.wedding_settings (
  id        int primary key default 1,
  reveal_at timestamptz not null default timestamptz '2027-01-15 20:00:00+02'
);
insert into public.wedding_settings (id) values (1) on conflict (id) do nothing;

-- 3) lock both tables down
alter table public.wedding_notes    enable row level security;
alter table public.wedding_settings enable row level security;

revoke all on public.wedding_notes    from anon;
revoke all on public.wedding_settings from anon;

grant insert on public.wedding_notes to anon;              -- write only
drop policy if exists wedding_notes_insert on public.wedding_notes;
create policy wedding_notes_insert on public.wedding_notes
  for insert to anon with check (true);

-- no select policy on either table: anon cannot read rows directly.

-- 4) the only way out: names always, bodies only after the moment
create or replace function public.wedding_notes_public()
returns table (id uuid, name text, created_at timestamptz, body text)
language sql
security definer
set search_path = public
as $$
  select n.id,
         n.name,
         n.created_at,
         case when now() >= s.reveal_at then n.body else null end as body
  from public.wedding_notes n
  cross join public.wedding_settings s
  order by n.created_at asc;
$$;

-- 5) and the clock itself, for the countdown
create or replace function public.wedding_reveal_at()
returns timestamptz
language sql
security definer
set search_path = public
as $$
  select reveal_at from public.wedding_settings where id = 1;
$$;

grant execute on function public.wedding_notes_public() to anon;
grant execute on function public.wedding_reveal_at()   to anon;

-- 6) let the API see the new functions
notify pgrst, 'reload schema';


-- ============================================================
--  handy, run by hand only
-- ============================================================
-- open the house right now (for a test), then put the real time back:
--   update public.wedding_settings set reveal_at = now() - interval '1 minute' where id = 1;
--   update public.wedding_settings set reveal_at = timestamptz '2027-01-15 20:00:00+02' where id = 1;
--
-- see everything (only the dashboard/owner can do this):
--   select * from public.wedding_notes order by created_at;
--
-- count:
--   select count(*) from public.wedding_notes;
--
-- delete the test rows:
--   delete from public.wedding_notes where name in ('test one','test two');
