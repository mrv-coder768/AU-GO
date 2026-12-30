-- Staging proposal. Apply before building with AU_GO_MANUAL_TRIPS=true.
-- Legacy and scheduled inserts retain their previous cutoff.
begin;
alter table public.trips add column manual_trip boolean not null default false;

create or replace function public.busmate_end_morning_trips()
returns void language plpgsql security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  local_day date := (now() at time zone 'Asia/Kolkata')::date;
  cutoff timestamptz := (local_day + time '10:00') at time zone 'Asia/Kolkata';
begin
  if extract(isodow from local_day) > 6 or now() < cutoff then
    return;
  end if;

  with closed as (
    update public.trips
       set status = 'completed', ended_at = cutoff
     where status = 'active' and not manual_trip
       and started_at >= (local_day::timestamp at time zone 'Asia/Kolkata')
       and started_at <= cutoff
    returning bus_id, driver_id, route_id
  )
  update public.driver_live_locations l
     set tracking_active = false
    from closed c
   where l.bus_id = c.bus_id and l.driver_id = c.driver_id
     and l.route_id = c.route_id and l.tracking_active and l.recorded_at <= cutoff;
end;
$$;
revoke execute on function public.busmate_end_morning_trips() from public, anon, authenticated;
grant execute on function public.busmate_end_morning_trips() to service_role;
commit;
