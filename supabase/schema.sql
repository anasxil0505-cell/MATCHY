-- MATCHY database schema (Supabase / PostgreSQL)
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
 venue_latitude double precision,
 venue_longitude double precision,
 players_count integer not null default 0 check (players_count >= 0),
 constraint future_match check (match_date >= current_date)
);
create table if not exists public.match_players (
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 joined_at timestamptz not null default now(),
 primary key(match_id,user_id)
);
create table if not exists public.profiles (
 user_id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null,
 phone text not null,
 height_cm integer not null check (height_cm between 100 and 250),
 football_level text not null default 'متوسط' check (football_level in ('مبتدئ','متوسط','متقدم','محترف')),
 city text not null default 'تمارة',
 cancellations_count integer not null default 0 check (cancellations_count >= 0),
 updated_at timestamptz not null default now()
);
create table if not exists public.player_locations (
 user_id uuid primary key references auth.users(id) on delete cascade,
 latitude double precision not null check (latitude between -90 and 90),
 longitude double precision not null check (longitude between -180 and 180),
 share_location boolean not null default false,
 updated_at timestamptz not null default now()
);
create table if not exists public.player_cancellations (
 id bigint generated always as identity primary key,
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 cancelled_at timestamptz not null default now()
);

alter table public.matches enable row level security;
alter table public.match_players enable row level security;
alter table public.profiles enable row level security;
alter table public.player_locations enable row level security;
alter table public.player_cancellations enable row level security;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;
create or replace function private.is_match_host_of_player(p_player_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
 select exists (
  select 1 from public.match_players mp
  join public.matches m on m.id=mp.match_id
  where mp.user_id=p_player_id and m.created_by=(select auth.uid())
 );
$$;
revoke all on function private.is_match_host_of_player(uuid) from public, anon;
grant execute on function private.is_match_host_of_player(uuid) to authenticated;

drop policy if exists "matches readable by everyone" on public.matches;
drop policy if exists "matches readable nearby or own" on public.matches;
create policy "matches readable nearby or own" on public.matches for select to authenticated
using (
 created_by=(select auth.uid())
 or exists (select 1 from public.profiles p where p.user_id=(select auth.uid()) and p.city=matches.city)
 or exists (
  select 1 from public.player_locations pl where pl.user_id=(select auth.uid())
  and matches.venue_latitude is not null and matches.venue_longitude is not null
  and 6371 * acos(least(1.0,greatest(-1.0,
   sin(radians(pl.latitude))*sin(radians(matches.venue_latitude))+
   cos(radians(pl.latitude))*cos(radians(matches.venue_latitude))*cos(radians(matches.venue_longitude-pl.longitude))
  ))) <= 25
 )
);
drop policy if exists "signed-in users create own matches" on public.matches;
create policy "signed-in users create own matches" on public.matches for insert to authenticated
with check ((select auth.uid())=created_by);
drop policy if exists "creators update own matches" on public.matches;
create policy "creators update own matches" on public.matches for update to authenticated
using ((select auth.uid())=created_by) with check ((select auth.uid())=created_by);
drop policy if exists "creators delete own matches" on public.matches;
create policy "creators delete own matches" on public.matches for delete to authenticated
using ((select auth.uid())=created_by);

drop policy if exists "players list memberships" on public.match_players;
create policy "players list memberships" on public.match_players for select to authenticated
using (user_id=(select auth.uid()) or exists(select 1 from public.matches m where m.id=match_players.match_id and m.created_by=(select auth.uid())));
drop policy if exists "users join as themselves" on public.match_players;
create policy "users join as themselves" on public.match_players for insert to authenticated
with check (
 (select auth.uid())=user_id and exists (
  select 1 from public.matches m where m.id=match_id and m.status='open'
  and (m.match_date+m.match_time) > (now() at time zone 'Africa/Casablanca')
  and m.players_count<m.capacity
 )
);
drop policy if exists "users leave own memberships" on public.match_players;
create policy "users leave own memberships" on public.match_players for delete to authenticated
using (
 (select auth.uid())=user_id and exists (
  select 1 from public.matches m where m.id=match_players.match_id
  and (m.match_date+m.match_time) > (now() at time zone 'Africa/Casablanca') + interval '1 hour'
 )
);

drop policy if exists "profiles owner or match host can read" on public.profiles;
create policy "profiles owner or match host can read" on public.profiles for select to authenticated
using (user_id=(select auth.uid()) or private.is_match_host_of_player(user_id));
drop policy if exists "users insert own profile" on public.profiles;
create policy "users insert own profile" on public.profiles for insert to authenticated
with check (user_id=(select auth.uid()));
drop policy if exists "users update own profile" on public.profiles;
create policy "users update own profile" on public.profiles for update to authenticated
using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));

drop policy if exists "players manage own location" on public.player_locations;
drop policy if exists "match hosts view shared player locations" on public.player_locations;
drop policy if exists "players or hosts read player locations" on public.player_locations;
drop policy if exists "players insert own location" on public.player_locations;
drop policy if exists "players update own location" on public.player_locations;
drop policy if exists "players delete own location" on public.player_locations;
create policy "players or hosts read player locations" on public.player_locations
for select to authenticated
using (user_id=(select auth.uid()) or (share_location=true and private.is_match_host_of_player(user_id)));
create policy "players insert own location" on public.player_locations
for insert to authenticated with check (user_id=(select auth.uid()));
create policy "players update own location" on public.player_locations
for update to authenticated using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));
create policy "players delete own location" on public.player_locations
for delete to authenticated using (user_id=(select auth.uid()));

drop policy if exists "players and match hosts read cancellation records" on public.player_cancellations;
create policy "players and match hosts read cancellation records" on public.player_cancellations for select to authenticated
using (user_id=(select auth.uid()) or exists(select 1 from public.matches m where m.id=player_cancellations.match_id and m.created_by=(select auth.uid())));

create or replace function private.enforce_match_capacity()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_capacity integer; v_count integer; v_status text; v_date date; v_time time;
begin
 select capacity,status,match_date,match_time into v_capacity,v_status,v_date,v_time
 from public.matches where id=new.match_id for update;
 if not found then raise exception 'المباراة غير موجودة'; end if;
 if v_status <> 'open' or (v_date+v_time) <= (now() at time zone 'Africa/Casablanca') then
  raise exception 'هذه المباراة لم تعد متاحة للانضمام';
 end if;
 select count(*) into v_count from public.match_players where match_id=new.match_id;
 if v_count >= v_capacity then raise exception 'اكتملت أماكن المباراة'; end if;
 return new;
end;
$$;
revoke all on function private.enforce_match_capacity() from public,anon,authenticated;
drop trigger if exists trg_enforce_match_capacity on public.match_players;
create trigger trg_enforce_match_capacity before insert on public.match_players
for each row execute function private.enforce_match_capacity();

create or replace function private.increment_match_player_count()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 update public.matches set players_count=players_count+1 where id=new.match_id;
 return new;
end;
$$;
revoke all on function private.increment_match_player_count() from public,anon,authenticated;
drop trigger if exists trg_increment_match_player_count on public.match_players;
create trigger trg_increment_match_player_count after insert on public.match_players
for each row execute function private.increment_match_player_count();

create or replace function public.record_player_cancellation()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 insert into public.player_cancellations(match_id,user_id) values (old.match_id,old.user_id);
 update public.profiles set cancellations_count=cancellations_count+1,updated_at=now() where user_id=old.user_id;
 update public.matches set players_count=greatest(0,players_count-1) where id=old.match_id;
 return old;
end;
$$;
revoke execute on function public.record_player_cancellation() from public, anon, authenticated;
drop trigger if exists trg_record_player_cancellation on public.match_players;
create trigger trg_record_player_cancellation after delete on public.match_players
for each row execute function public.record_player_cancellation();

create index if not exists matches_date_city_idx on public.matches(match_date,city);
create index if not exists match_players_match_idx on public.match_players(match_id);
create index if not exists profiles_city_idx on public.profiles(city);
create index if not exists player_cancellations_user_idx on public.player_cancellations(user_id);

revoke all on table public.matches,public.match_players,public.profiles,public.player_locations,public.player_cancellations from anon,authenticated;
grant select,insert,update,delete on public.matches to authenticated;
grant select,insert,delete on public.match_players to authenticated;
grant select,insert,update on public.profiles to authenticated;
grant select,insert,update on public.player_locations to authenticated;
grant select on public.player_cancellations to authenticated;


-- MATCHY additions: mandatory pre-match training and post-match player ratings.
alter table public.matches
 add column if not exists training_required boolean not null default false;

create table if not exists public.player_ratings (
 id uuid primary key default gen_random_uuid(),
 match_id uuid not null references public.matches(id) on delete cascade,
 rated_by uuid not null references auth.users(id) on delete cascade,
 rated_user uuid not null references auth.users(id) on delete cascade,
 rating smallint not null check (rating between 1 and 5),
 created_at timestamptz not null default now(),
 constraint player_ratings_no_self_rating check (rated_by <> rated_user),
 constraint player_ratings_once_per_match unique (match_id,rated_by,rated_user)
);
alter table public.player_ratings enable row level security;
drop policy if exists "ratings visible to signed-in users" on public.player_ratings;
create policy "ratings visible to signed-in users" on public.player_ratings for select to authenticated using (true);
drop policy if exists "participants rate each other after match" on public.player_ratings;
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

-- Players in the same match can see participant IDs and profile names for rating.
drop policy if exists "players list memberships" on public.match_players;
create policy "players list memberships" on public.match_players for select to authenticated
using (
 user_id=(select auth.uid())
 or exists(select 1 from public.matches m where m.id=match_players.match_id and m.created_by=(select auth.uid()))
 or exists(select 1 from public.match_players mine where mine.match_id=match_players.match_id and mine.user_id=(select auth.uid()))
);
drop policy if exists "profiles owner or match host can read" on public.profiles;
create policy "profiles owner host or co-player can read" on public.profiles for select to authenticated
using (
 user_id=(select auth.uid()) or private.is_match_host_of_player(user_id)
 or exists(
  select 1 from public.match_players target
  join public.match_players viewer on viewer.match_id=target.match_id
  where target.user_id=profiles.user_id and viewer.user_id=(select auth.uid())
 )
);


create or replace function private.is_match_participant_of_match(p_match_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
 select (select auth.uid()) is not null and exists(
  select 1 from public.match_players mp
  where mp.match_id=p_match_id and mp.user_id=(select auth.uid())
 );
$$;
create or replace function private.is_match_participant_of_player(p_player_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
 select (select auth.uid()) is not null and exists(
  select 1 from public.match_players target
  join public.match_players viewer on viewer.match_id=target.match_id
  where target.user_id=p_player_id and viewer.user_id=(select auth.uid())
 );
$$;
revoke all on function private.is_match_participant_of_match(uuid) from public,anon;
revoke all on function private.is_match_participant_of_player(uuid) from public,anon;
grant execute on function private.is_match_participant_of_match(uuid) to authenticated;
grant execute on function private.is_match_participant_of_player(uuid) to authenticated;

drop policy if exists "players list memberships" on public.match_players;
create policy "players list memberships" on public.match_players for select to authenticated
using (
 user_id=(select auth.uid())
 or exists(select 1 from public.matches m where m.id=match_players.match_id and m.created_by=(select auth.uid()))
 or private.is_match_participant_of_match(match_id)
);
drop policy if exists "profiles owner or match host can read" on public.profiles;
drop policy if exists "profiles owner host or co-player can read" on public.profiles;
create policy "profiles owner host or co-player can read" on public.profiles for select to authenticated
using (
 user_id=(select auth.uid())
 or private.is_match_host_of_player(user_id)
 or private.is_match_participant_of_player(user_id)
);

create or replace function public.get_match_player_names(p_match_id uuid)
returns table(user_id uuid, full_name text)
language plpgsql
security definer
set search_path = ''
as $$
begin
 if (select auth.uid()) is null or not exists (
  select 1 from public.matches m
  where m.id=p_match_id
    and (m.created_by=(select auth.uid()) or private.is_match_participant_of_match(p_match_id))
 ) then
  raise exception 'غير مصرح بعرض أسماء لاعبي هذه المباراة';
 end if;
 return query
 select p.user_id,p.full_name
 from public.match_players mp
 join public.profiles p on p.user_id=mp.user_id
 where mp.match_id=p_match_id;
end;
$$;
revoke all on function public.get_match_player_names(uuid) from public,anon;
grant execute on function public.get_match_player_names(uuid) to authenticated;

drop policy if exists "profiles owner host or co-player can read" on public.profiles;
drop policy if exists "profiles owner or match host can read" on public.profiles;
create policy "profiles owner or match host can read" on public.profiles for select to authenticated
using (user_id=(select auth.uid()) or private.is_match_host_of_player(user_id));
