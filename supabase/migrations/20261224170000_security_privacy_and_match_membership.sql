-- MATCHY security and match-membership hardening.
-- Apply after the existing 20261223 migrations.

begin;

-- A host relationship is valid only for a current, open match.
create or replace function private.is_match_host_of_player(p_player_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1
    from public.match_players mp
    join public.matches m on m.id = mp.match_id
    where mp.user_id = p_player_id
      and m.created_by = (select auth.uid())
      and m.status = 'open'
      and (m.match_date + m.match_time) > (now() at time zone 'Africa/Casablanca')
  );
$$;
revoke all on function private.is_match_host_of_player(uuid) from public, anon;
grant execute on function private.is_match_host_of_player(uuid) to authenticated;

-- Profiles contain phone numbers: only the owner may query the table directly.
drop policy if exists "profiles owner or match host can read" on public.profiles;
drop policy if exists "profiles owner host or co-player can read" on public.profiles;
drop policy if exists "profiles owner or match host can read" on public.profiles;
create policy "profiles owner reads own profile"
on public.profiles for select to authenticated
using (user_id = (select auth.uid()));

-- Location is visible to its owner, or to the host of an open future match
-- that this player has actually joined. No historical host relationship grants access.
drop policy if exists "players or hosts read player locations" on public.player_locations;
drop policy if exists "match hosts view shared player locations" on public.player_locations;
drop policy if exists "players manage own location" on public.player_locations;
create policy "owner or current match host reads shared location"
on public.player_locations for select to authenticated
using (
  user_id = (select auth.uid())
  or (
    share_location = true
    and exists (
      select 1
      from public.match_players mp
      join public.matches m on m.id = mp.match_id
      where mp.user_id = player_locations.user_id
        and m.created_by = (select auth.uid())
        and m.status = 'open'
        and (m.match_date + m.match_time) > (now() at time zone 'Africa/Casablanca')
    )
  )
);

-- Ratings must not be globally enumerable by every signed-in account.
drop policy if exists "ratings visible to signed-in users" on public.player_ratings;
drop policy if exists "participants read match ratings" on public.player_ratings;
create policy "participants read match ratings"
on public.player_ratings for select to authenticated
using (
  rated_by = (select auth.uid())
  or rated_user = (select auth.uid())
  or private.is_match_participant_of_match(match_id)
);

-- Make the organizer an actual member so capacity, player counts and ratings
-- consistently include the organizer. Existing matches are backfilled only
-- when a slot is available; full matches are left untouched.
create or replace function private.add_match_host_as_player()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.match_players(match_id, user_id)
  values (new.id, new.created_by)
  on conflict (match_id, user_id) do nothing;
  return new;
end;
$$;
revoke all on function private.add_match_host_as_player() from public, anon, authenticated;
drop trigger if exists trg_add_match_host_as_player on public.matches;
create trigger trg_add_match_host_as_player
after insert on public.matches
for each row execute function private.add_match_host_as_player();

insert into public.match_players(match_id, user_id)
select m.id, m.created_by
from public.matches m
where m.status = 'open'
  and (m.match_date + m.match_time) > (now() at time zone 'Africa/Casablanca')
  and (
    select count(*) from public.match_players mp where mp.match_id = m.id
  ) < m.capacity
on conflict (match_id, user_id) do nothing;

-- A narrowly scoped RPC returns private participant details only to the host
-- of the exact match. Coordinates are returned only while location sharing
-- is enabled and the match is still open and in the future.
create or replace function private.get_match_player_details_internal(p_match_id uuid)
returns table (
  user_id uuid,
  full_name text,
  phone text,
  height_cm integer,
  football_level text,
  cancellations_count integer,
  average_rating numeric,
  rating_count bigint,
  latitude double precision,
  longitude double precision,
  share_location boolean
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null or not exists (
    select 1
    from public.matches m
    where m.id = p_match_id
      and m.created_by = (select auth.uid())
  ) then
    raise exception 'غير مصرح بعرض بيانات لاعبي هذه المباراة';
  end if;

  return query
  select
    p.user_id,
    p.full_name,
    p.phone,
    p.height_cm,
    p.football_level,
    p.cancellations_count,
    coalesce(r.average_rating, 0)::numeric,
    coalesce(r.rating_count, 0)::bigint,
    case
      when pl.share_location = true
       and m.status = 'open'
       and (m.match_date + m.match_time) > (now() at time zone 'Africa/Casablanca')
      then pl.latitude else null
    end,
    case
      when pl.share_location = true
       and m.status = 'open'
       and (m.match_date + m.match_time) > (now() at time zone 'Africa/Casablanca')
      then pl.longitude else null
    end,
    coalesce(
      pl.share_location = true
      and m.status = 'open'
      and (m.match_date + m.match_time) > (now() at time zone 'Africa/Casablanca'),
      false
    )
  from public.match_players mp
  join public.profiles p on p.user_id = mp.user_id
  join public.matches m on m.id = mp.match_id
  left join public.player_locations pl on pl.user_id = mp.user_id
  left join lateral (
    select avg(pr.rating)::numeric as average_rating, count(*)::bigint as rating_count
    from public.player_ratings pr
    where pr.rated_user = mp.user_id
  ) r on true
  where mp.match_id = p_match_id
  order by mp.joined_at;
end;
$$;
revoke all on function private.get_match_player_details_internal(uuid) from public, anon, authenticated;
grant execute on function private.get_match_player_details_internal(uuid) to authenticated;

-- Expose only an invoker wrapper through the Data API; privileged lookup stays private.
create or replace function public.get_match_player_details(p_match_id uuid)
returns table (
  user_id uuid,
  full_name text,
  phone text,
  height_cm integer,
  football_level text,
  cancellations_count integer,
  average_rating numeric,
  rating_count bigint,
  latitude double precision,
  longitude double precision,
  share_location boolean
)
language sql
security invoker
set search_path = ''
as $
  select * from private.get_match_player_details_internal(p_match_id);
$;
revoke all on function public.get_match_player_details(uuid) from public, anon;
grant execute on function public.get_match_player_details(uuid) to authenticated;

-- Keep the existing player-name RPC invoker-only as well.
create or replace function private.get_match_player_names_internal(p_match_id uuid)
returns table(user_id uuid, full_name text)
language plpgsql
security definer
set search_path = ''
as $
begin
  if (select auth.uid()) is null or not exists (
    select 1 from public.matches m
    where m.id = p_match_id
      and (m.created_by = (select auth.uid()) or private.is_match_participant_of_match(p_match_id))
  ) then
    raise exception 'غير مصرح بعرض أسماء لاعبي هذه المباراة';
  end if;
  return query
  select p.user_id, p.full_name
  from public.match_players mp
  join public.profiles p on p.user_id = mp.user_id
  where mp.match_id = p_match_id;
end;
$;
revoke all on function private.get_match_player_names_internal(uuid) from public, anon, authenticated;
grant execute on function private.get_match_player_names_internal(uuid) to authenticated;

create or replace function public.get_match_player_names(p_match_id uuid)
returns table(user_id uuid, full_name text)
language sql
security invoker
set search_path = ''
as $
  select * from private.get_match_player_names_internal(p_match_id);
$;
revoke all on function public.get_match_player_names(uuid) from public, anon;
grant execute on function public.get_match_player_names(uuid) to authenticated;

commit;
