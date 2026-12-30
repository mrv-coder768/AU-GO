with scenarios(label,manual,active,started,expected) as (values
('legacy morning',false,true,timestamptz '2026-12-30 09:59+05:30',true),
('manual morning',true,true,timestamptz '2026-12-30 09:59+05:30',false),
('manual evening',true,true,timestamptz '2026-12-30 18:00+05:30',false),
('already completed',false,false,timestamptz '2026-12-30 09:00+05:30',false),
('after cutoff',false,true,timestamptz '2026-12-30 10:01+05:30',false),
('overnight',false,true,timestamptz '2026-12-29 22:00+05:30',false),
('exact cutoff',false,true,timestamptz '2026-12-30 10:00+05:30',true)
), checks as (
 select label, expected = (active and not manual and
 started >= timestamptz '2026-12-30 00:00+05:30' and
 started <= timestamptz '2026-12-30 10:00+05:30') as passed from scenarios
)
select count(*) cases, count(*) filter(where passed) passed, array_agg(label) filter(where not passed) failed from checks;
