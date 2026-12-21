-- GPS runs: exact distance, a thinned pace series, the (already trimmed) route and how the run was recorded.
alter table runs
  add column distance_m double precision check (distance_m is null or (distance_m >= 0 and distance_m <= 500000)),
  add column series jsonb,
  add column route jsonb,
  add column source text check (source is null or source in ('gps', 'manual', 'gpx'));
