-- Small tables built from the trips, so the analysis and the map don't have to
-- read a million rows each time.
ANALYZE trips;

DROP TABLE IF EXISTS stations, bike_moves_hourly, daily_trips, station_profile,
                     trips_per_hour, electric_time_saved, connections CASCADE;

-- Grain: one row per station, with its most used name.
CREATE TABLE stations AS
SELECT station_id,
       (array_agg(station ORDER BY trips DESC, station COLLATE "C"))[1]  AS station,
       CASE left(station_id, 2) WHEN 'HB' THEN 'Hoboken'
                                ELSE 'Jersey City' END       AS city,
       sum(lat * trips) / sum(trips)                         AS lat,
       sum(lng * trips) / sum(trips)                         AS lng
FROM station_sightings
GROUP BY station_id;
ALTER TABLE stations ADD PRIMARY KEY (station_id);

-- Grain: station, date and hour. Each trip takes a bike out at one station and
-- brings it in at another.
--
-- Only trips that start and end at these stations count. Trips coming in from
-- New York are published in a different file, so counting the ones going out
-- would make every station look like it loses bikes.
CREATE TABLE bike_moves_hourly AS
WITH local_trips AS (
    SELECT t.*
    FROM trips t
    JOIN stations s ON s.station_id = t.start_station_id
    JOIN stations e ON e.station_id = t.end_station_id
),
moves AS (
    SELECT start_station_id AS station_id, started_at AS moved_at, 1 AS bikes_out, 0 AS bikes_in FROM local_trips
    UNION ALL
    SELECT end_station_id, ended_at, 0, 1 FROM local_trips
)
SELECT station_id,
       moved_at::date                          AS day,
       extract(hour FROM moved_at)::int        AS hour,
       extract(isodow FROM moved_at) < 6       AS is_weekday,
       sum(bikes_out)::int                     AS bikes_out,
       sum(bikes_in)::int                      AS bikes_in
FROM moves
GROUP BY 1, 2, 3, 4;
ALTER TABLE bike_moves_hourly ADD PRIMARY KEY (station_id, day, hour);

-- Grain: one row per calendar day. It starts from a calendar because a day with
-- no trips has no rows in trips, and those days matter here.
CREATE TABLE daily_trips AS
SELECT c.day::date                             AS day,
       extract(isodow FROM c.day) < 6          AS is_weekday,
       count(t.ride_id)::int                   AS trips
FROM generate_series(DATE '2025-12-01', DATE '2026-11-30', INTERVAL '1 day') AS c(day)
LEFT JOIN trips t ON t.started_at >= c.day AND t.started_at < c.day + INTERVAL '1 day'
GROUP BY c.day;
ALTER TABLE daily_trips ADD PRIMARY KEY (day);

-- Grain: station, season, weekday or weekend, hour. Average change in bikes in
-- that hour, and the running level since midnight.
--
-- Stations open, close and move during the year. River St & Newark St closed on
-- July 31, for example. So each average is divided by the days the station was
-- open in that season, not by all the days in it. A station counts as open from
-- its first to its last trip.
CREATE TABLE station_profile AS
WITH seasons (season, from_day, to_day) AS (
    VALUES ('winter', DATE '2025-12-01', DATE '2026-02-28'),
           ('spring', DATE '2026-03-01', DATE '2026-05-31'),
           ('summer', DATE '2026-06-01', DATE '2026-08-31'),
           ('fall',   DATE '2026-09-01', DATE '2026-11-30')
),
lifetimes AS (
    SELECT station_id, min(day) AS first_day, max(day) AS last_day
    FROM bike_moves_hourly
    GROUP BY station_id
),
open_days AS (
    SELECT l.station_id, s.season, s.from_day, s.to_day, d.is_weekday, count(*) AS days
    FROM lifetimes l
    JOIN seasons s     ON l.first_day <= s.to_day AND l.last_day >= s.from_day
    JOIN daily_trips d ON d.day BETWEEN greatest(l.first_day, s.from_day)
                                    AND least(l.last_day, s.to_day)
    GROUP BY 1, 2, 3, 4, 5
),
hourly AS (
    SELECT o.station_id, o.season, o.is_weekday, o.days, h.hour,
           coalesce(sum(m.bikes_in - m.bikes_out), 0)::numeric / o.days AS change,
           coalesce(sum(m.bikes_in + m.bikes_out), 0)::numeric / o.days AS moves
    FROM open_days o
    CROSS JOIN generate_series(0, 23) AS h(hour)
    LEFT JOIN bike_moves_hourly m
           ON m.station_id = o.station_id
          AND m.hour = h.hour
          AND m.is_weekday = o.is_weekday
          AND m.day BETWEEN o.from_day AND o.to_day
    WHERE o.days >= 8     -- fewer days than that is not a pattern
    GROUP BY o.station_id, o.season, o.is_weekday, o.days, h.hour
)
SELECT *,
       sum(change) OVER (PARTITION BY station_id, season, is_weekday ORDER BY hour) AS level
FROM hourly;
ALTER TABLE station_profile ADD PRIMARY KEY (station_id, season, is_weekday, hour);

ANALYZE;
