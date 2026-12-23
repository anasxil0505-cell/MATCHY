-- MATCHY Supabase schema
create extension if not exists pgcrypto;
create table if not exists public.matches (
 id uuid primary key default gen_random_uuid(),
 city text not null,
 venue text not null,
 match_date date not null,
 match_time time not null,
 capacity integer not null check (capacity between 2 and 30),
 level text not null default 'أي مستوى',
 notes text,
 created_by uuid not null references auth.users(id) on delete cascade,
 status text not null default 'open' check (status in ('open','cancelled')),
 created_at timestamptz not null default now(),
 constraint future_match check (match_date >= current_date)
);
create table if not exists public.match_players (
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 joined_at timestamptz not null default now(),
 primary key(match_id,user_id)
);
alter table public.matches enable row level security;
alter table public.match_players enable row level security;
create policy "matches readable by everyone" on public.matches for select to anon, authenticated using (true);
create policy "signed-in users create own matches" on public.matches for insert to authenticated with check (auth.uid()=created_by);
create policy "creators update own matches" on public.matches for update to authenticated using (auth.uid()=created_by) with check (auth.uid()=created_by);
create policy "creators delete own matches" on public.matches for delete to authenticated using (auth.uid()=created_by);
create policy "players list memberships" on public.match_players for select to anon, authenticated using (true);
create policy "users join as themselves" on public.match_players for insert to authenticated with check ((select auth.uid())=user_id and exists(select 1 from public.matches m where m.id=match_id and m.status='open' and m.match_date>=current_date and (select count(*) from public.match_players p where p.match_id=m.id)<m.capacity));
create policy "users leave own memberships" on public.match_players for delete to authenticated using ((select auth.uid())=user_id);
create index if not exists matches_date_city_idx on public.matches(match_date,city);
create index if not exists match_players_match_idx on public.match_players(match_id);


-- Explicit client grants: visitors browse matches only.
revoke all on table public.matches, public.match_players from anon, authenticated;
grant select on table public.matches, public.match_players to anon;
grant select, insert, update, delete on table public.matches to authenticated;
grant select, insert, delete on table public.match_players to authenticated;
