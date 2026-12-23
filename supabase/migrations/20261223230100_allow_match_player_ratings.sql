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
