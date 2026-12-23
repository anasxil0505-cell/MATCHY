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
