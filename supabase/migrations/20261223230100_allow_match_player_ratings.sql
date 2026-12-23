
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
