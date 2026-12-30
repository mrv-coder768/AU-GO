-- Disposable PostgreSQL instance only. Never run on a shared project.
\set ON_ERROR_STOP on
do $$ begin
  if current_database() <> 'augo_ci' or to_regclass('public.trips') is not null then
    raise exception 'Requires empty augo_ci database';
  end if;
end $$;
create role anon;
create role authenticated;
create role service_role;
create table public.trips (
  id int primary key, bus_id text, driver_id int, route_id int, status text,
  started_at timestamptz, ended_at timestamptz
);
create table public.bus_locations (trip_id int primary key references trips, recorded_at timestamptz);
create table public.driver_live_locations (
  bus_id text primary key, driver_id int, route_id int, recorded_at timestamptz, tracking_active boolean
);
grant select on all tables in schema public to anon;
alter table public.trips enable row level security;
alter table public.bus_locations enable row level security;
alter table public.driver_live_locations enable row level security;
create policy active_trips on public.trips for select to anon using (status='active');
create policy trip_position on public.bus_locations for select to anon using (exists(select from trips where id=trip_id));
create policy legacy_live on public.driver_live_locations for select to anon using (tracking_active);
