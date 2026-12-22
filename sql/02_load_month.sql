-- Loads one monthly file from standard input. load.sh calls it like this:
--   unzip -p JC-202611.zip | psql -v month=2026-11-01 -f sql/02_load_month.sql
--
-- Running it twice for the same month gives the same result, because the month's
-- old rows are removed first. It is all one transaction, so a bad file leaves
-- the tables as they were.
\set ON_ERROR_STOP on
SET search_path = bikes;
SET client_min_messages = warning;

BEGIN;

CREATE TEMP TABLE incoming (
    ride_id text, bike_type text, started_at timestamp, ended_at timestamp,
    start_station text, start_station_id text, end_station text, end_station_id text,
    start_lat double precision, start_lng double precision,
    end_lat double precision, end_lng double precision, rider_type text
) ON COMMIT DROP;

\copy incoming FROM pstdin CSV HEADER

DELETE FROM trips             WHERE source_month = :'month';
DELETE FROM station_sightings WHERE source_month = :'month';
DELETE FROM load_log          WHERE source_month = :'month';

INSERT INTO station_sightings
SELECT :'month', start_station_id, start_station, count(*), avg(start_lat), avg(start_lng)
FROM incoming
WHERE start_station_id IS NOT NULL
GROUP BY start_station_id, start_station;

-- Each row gets the first reason that applies, so the log adds up to the file.
WITH checked AS (
    SELECT *,
           CASE
               WHEN ended_at <= started_at                        THEN 'ended_before_start'
               WHEN ended_at - started_at > INTERVAL '3 hours'    THEN 'over_3_hours'
               WHEN started_at <  DATE '2025-12-01'
                 OR started_at >= DATE '2026-12-01'               THEN 'outside_year'
               ELSE 'ok'
           END AS verdict
    FROM incoming
),
inserted AS (
    -- a trip around midnight at the end of a month can be in two files
    INSERT INTO trips (ride_id, started_at, ended_at, start_station_id, end_station_id,
                       is_electric, is_member, source_month)
    SELECT ride_id, started_at, ended_at, start_station_id, end_station_id,
           bike_type = 'electric_bike', rider_type = 'member', :'month'
    FROM checked
    WHERE verdict = 'ok'
    ON CONFLICT (ride_id, started_at) DO NOTHING
    RETURNING 1
)
INSERT INTO load_log (source_month, rows_in_file, ended_before_start, over_3_hours,
                      outside_year, already_loaded, loaded)
SELECT :'month',
       count(*),
       count(*) FILTER (WHERE verdict = 'ended_before_start'),
       count(*) FILTER (WHERE verdict = 'over_3_hours'),
       count(*) FILTER (WHERE verdict = 'outside_year'),
       count(*) FILTER (WHERE verdict = 'ok') - (SELECT count(*) FROM inserted),
       (SELECT count(*) FROM inserted)
FROM checked;

COMMIT;
