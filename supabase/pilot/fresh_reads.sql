-- Staging only. These restrictive policies narrow existing anonymous SELECT
-- policies. They do not grant access or establish a student's identity.
-- Confirm both visible fresh data and denied stale data on staging.
-- Keep authenticated driver upsert permissions separate.
begin;
create policy student_fresh_trip_fix on public.bus_locations
as restrictive for select to anon
using (
  recorded_at > now() - interval '60 seconds'
  and recorded_at <= now() + interval '5 seconds'
  and exists (
    select 1 from public.trips t
    where t.id = bus_locations.trip_id and t.status = 'active'
      and t.started_at <= bus_locations.recorded_at
  )
);

create policy student_fresh_live_fix on public.driver_live_locations
as restrictive for select to anon
using (
  tracking_active
  and recorded_at > now() - interval '60 seconds'
  and recorded_at <= now() + interval '5 seconds'
  and exists (
    select 1 from public.trips t
    where t.status = 'active' and t.bus_id = driver_live_locations.bus_id
      and t.driver_id = driver_live_locations.driver_id
      and t.route_id = driver_live_locations.route_id
      and t.started_at <= driver_live_locations.recorded_at
  )
);
commit;
