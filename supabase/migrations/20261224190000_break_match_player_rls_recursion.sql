-- Break the RLS dependency cycle between matches, match_players and player_locations.
-- The helper returns only a boolean and reads the membership tables with a tightly scoped
-- SECURITY DEFINER context so player_locations RLS does not recurse back into match_players.

create or replace function private.is_shared_location_visible_to_match_host(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.uid()) is not null
    and exists (
      select 1
      from public.match_players mp
      join public.matches m on m.id = mp.match_id
      where mp.user_id = p_user_id
        and m.created_by = (select auth.uid())
        and m.status = 'open'
        and (m.match_date + m.match_time) > (now() at time zone 'Africa/Casablanca')
    );
$function$;

revoke all on function private.is_shared_location_visible_to_match_host(uuid) from public, anon;
grant execute on function private.is_shared_location_visible_to_match_host(uuid) to authenticated;

drop policy if exists "owner or current match host reads shared location" on public.player_locations;

create policy "owner or current match host reads shared location"
on public.player_locations
for select
to authenticated
using (
  user_id = (select auth.uid())
  or (
    share_location = true
    and private.is_shared_location_visible_to_match_host(user_id)
  )
);
