-- Read-only aggregate checks for the AU GO owner. No application rows returned.
-- Scope: selected public tables and role privileges. Does not test RLS behavior.
with expected(name) as (
  values ('bus_locations'), ('bus_notification_logs'), ('bus_stop_arrival_checks'),
    ('bus_trip_stop_progress'), ('buses'), ('driver_assignments'),
    ('driver_live_locations'), ('drivers'), ('profiles'), ('routes'),
    ('stops'), ('student_devices'), ('trip_stop_eta'), ('trips')
), inventory as (
  select e.name, c.oid, c.relrowsecurity
  from expected e
  left join pg_catalog.pg_class c
    on c.relnamespace = 'public'::regnamespace and c.relname = e.name
    and c.relkind in ('r', 'p')
)
select current_timestamp at time zone 'UTC' as checked_at_utc,
       count(*) as expected_tables,
       count(oid) as present_tables,
       count(*) filter (where relrowsecurity) as rls_enabled,
       count(*) filter (where has_any_column_privilege('anon', oid, 'INSERT')
         or has_any_column_privilege('anon', oid, 'UPDATE')
         or has_table_privilege('anon', oid, 'DELETE, TRUNCATE')) as anon_writable_tables,
       bool_or(has_any_column_privilege('anon', oid, 'SELECT'))
         filter (where name = 'drivers') as anon_driver_read_grant,
       bool_or(has_any_column_privilege('anon', oid, 'SELECT'))
         filter (where name = 'student_devices') as anon_device_read_grant
from inventory;
