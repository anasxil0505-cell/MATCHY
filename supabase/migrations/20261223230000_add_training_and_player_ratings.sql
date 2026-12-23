alter table public.matches add column if not exists training_required boolean not null default false;

create table if not exists public.player_ratings (
 id uuid primary key default gen_random_uuid(),
 match_id uuid not null references public.matches(id) on delete cascade,
 rated_by uuid not null references auth.users(id) on delete cascade,
 rated_user uuid not null references auth.users(id) on delete cascade,
 rating smallint not null check (rating between 1 and 5),
 created_at timestamptz not null default now(),
 constraint player_ratings_no_self_rating check (rated_by <> rated_user),
 constraint player_ratings_once_per_match unique (match_id, rated_by, rated_user)
);
alter table public.player_ratings enable row level security;
create policy "ratings visible to signed-in users" on public.player_ratings for select to authenticated using (true);
create policy "participants rate each other after match" on public.player_ratings for insert to authenticated
with check (
 rated_by=(select auth.uid()) and rated_by<>rated_user
 and exists(select 1 from public.match_players mp where mp.match_id=player_ratings.match_id and mp.user_id=rated_by)
 and exists(select 1 from public.match_players mp where mp.match_id=player_ratings.match_id and mp.user_id=rated_user)
 and exists(select 1 from public.matches m where m.id=player_ratings.match_id and (m.match_date+m.match_time)<=(now() at time zone 'Africa/Casablanca'))
);
revoke all on table public.player_ratings from anon,authenticated;
grant select,insert on public.player_ratings to authenticated;
create index if not exists player_ratings_rated_user_idx on public.player_ratings(rated_user);
create index if not exists player_ratings_match_idx on public.player_ratings(match_id);
