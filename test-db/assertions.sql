-- Synthetic records only, using a disposable local database.
\set ON_ERROR_STOP on
begin;
insert into trips(id,bus_id,driver_id,route_id,status,started_at)
select i,i::text,i,i,case when i=5 then 'completed' else 'active' end,
  now() - case when i=6 then interval '1 second' else interval '5 minutes' end
from generate_series(1,7) i;
insert into bus_locations
select id,now() + case id when 2 then interval '-60 seconds' when 3 then interval '6 seconds'
when 6 then interval '-2 seconds' else interval '-1 second' end from trips;
insert into driver_live_locations
select trip_id::text,case when trip_id=4 then 99 else trip_id end,trip_id,recorded_at,trip_id<>7 from bus_locations;
set local role anon;
do $$ begin
  if (select array_agg(trip_id order by trip_id) from bus_locations) is distinct from array[1,4,7] then
    raise exception 'Trip row filtering failed';
  end if;
  if (select array_agg(bus_id order by bus_id) from driver_live_locations) is distinct from array['1'] then
    raise exception 'Legacy location filtering failed';
  end if;
  if has_function_privilege('anon','public.busmate_end_morning_trips()', 'execute') then
    raise exception 'Anonymous user can run cleanup';
  end if;
end $$;
rollback;
begin;
insert into trips(id,bus_id,driver_id,route_id,status,started_at,manual_trip) values
(1,'1',1,1,'active','2026-12-30 08:00+05:30',false),
(2,'2',2,2,'active','2026-12-30 08:00+05:30',true),
(3,'3',3,3,'active','2026-12-30 10:01+05:30',false),
(4,'4',4,4,'active','2026-12-29 23:59+05:30',false),
(5,'5',5,5,'active','2026-12-30 10:00+05:30',false);
insert into driver_live_locations
select bus_id,case when id=5 then 99 else driver_id end,route_id,started_at,true from trips;
select public.busmate_end_morning_trips();
select public.busmate_end_morning_trips();
do $$ begin
  if (select array_agg(id order by id) from trips where status='completed') is distinct from array[1,5] then
    raise exception 'Trip cleanup selection failed';
  end if;
  if (select array_agg(bus_id) from driver_live_locations where not tracking_active) is distinct from array['1'] then
    raise exception 'Live cleanup incorrectly scoped';
  end if;
  if exists(select from driver_live_locations where bus_id='1' and recorded_at <> '2026-12-30 08:00+05:30') then
    raise exception 'Cleanup changed GPS timestamp';
  end if;
end $$;
rollback;
