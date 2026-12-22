-- Q3. Which stations fill up, which run dry, and which fix themselves?
-- These use fall, September to November 2026, because it is the latest season
-- and shows the stations as they are now.
-- Morning (6-10) and evening (16-20) change in bikes on an average weekday.
\o results/04_commute_flow.csv
WITH flow AS (
    SELECT station_id,
           sum(change) FILTER (WHERE hour BETWEEN 6  AND 9)   AS morning,
           sum(change) FILTER (WHERE hour BETWEEN 16 AND 19)  AS evening
    FROM station_profile
    WHERE season = 'fall' AND is_weekday
    GROUP BY station_id
),
ranked AS (
    SELECT *,
           row_number() OVER (ORDER BY morning DESC) AS fills,
           row_number() OVER (ORDER BY morning)      AS drains
    FROM flow
)
SELECT CASE WHEN fills <= 8 THEN 'Fills up in the morning'
            ELSE 'Runs down in the morning' END AS pattern,
       station, city,
       round(morning, 1) AS morning_change,
       round(evening, 1) AS evening_change
FROM ranked
JOIN stations USING (station_id)
WHERE fills <= 8 OR drains <= 8
ORDER BY morning DESC;
\o

-- Two different problems look the same at 10 AM. Some stations swing a lot but
-- are back where they started by midnight. Others lose or gain bikes every day
-- and never recover without a truck. "swing" is the distance between the
-- fullest and emptiest point of the day, "left_at_midnight" is what remains.
CREATE VIEW station_swing AS
SELECT station_id, station, city,
       greatest(max(level), 0) - least(min(level), 0)      AS swing,
       (array_agg(hour + 1 ORDER BY level DESC, hour))[1]  AS fullest_at,
       (array_agg(level ORDER BY hour DESC))[1]            AS left_at_midnight
FROM station_profile
JOIN stations USING (station_id)
WHERE season = 'fall' AND is_weekday
GROUP BY station_id, station, city;

\o results/05_swing_and_recovery.csv
SELECT station, city,
       round(swing)                AS swing,
       fullest_at,
       round(left_at_midnight, 1)  AS left_at_midnight
FROM station_swing
ORDER BY station_swing.swing DESC
LIMIT 10;
\o

-- The stations that don't recover: average change per day, all days of the week.
CREATE VIEW station_drift AS
SELECT station_id, station, city,
       sum(bikes_out)                               AS trips_out,
       sum(bikes_in)                                AS trips_in,
       sum(bikes_in - bikes_out) / 91.0             AS bikes_per_day     -- fall has 91 days
FROM bike_moves_hourly
JOIN stations USING (station_id)
WHERE day BETWEEN DATE '2026-09-01' AND DATE '2026-11-30'
GROUP BY station_id, station, city;

\o results/06_daily_drift.csv
SELECT station, city, trips_out, trips_in,
       round(bikes_per_day, 1)                              AS bikes_per_day,
       round(100.0 * (trips_in - trips_out) / trips_out, 1) AS pct_of_trips_out
FROM station_drift
ORDER BY abs(station_drift.bikes_per_day) DESC
LIMIT 10;
\o

-- Averages hide bad days, so this keeps the morning gain of every single weekday.
CREATE VIEW morning_gain AS
SELECT station_id, station, day,
       coalesce(sum(bikes_in - bikes_out) FILTER (WHERE hour BETWEEN 6 AND 9), 0) AS gain
FROM bike_moves_hourly
JOIN stations USING (station_id)
WHERE is_weekday AND day <= DATE '2026-11-30'
GROUP BY station_id, station, day;

-- Its spread in the fall, for the five stations that gain most.
\o results/07_morning_gain_spread.csv
SELECT station,
       count(*)                                           AS weekdays,
       round(avg(gain))                                   AS average,
       percentile_disc(0.1) WITHIN GROUP (ORDER BY gain)  AS quiet_day_p10,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY gain)  AS typical_day,
       percentile_disc(0.9) WITHIN GROUP (ORDER BY gain)  AS busy_day_p90,
       max(gain)                                          AS highest
FROM morning_gain
WHERE day >= DATE '2026-09-01'
GROUP BY station_id, station
ORDER BY avg(gain) DESC
LIMIT 5;

-- Stations with less than 300 days between their first and last trip opened or
-- closed during the year. Year-long totals can't be compared for these.
\o results/08_openings_and_closings.csv
SELECT station, city,
       min(day)                                                      AS first_trip,
       max(day)                                                      AS last_trip,
       sum(bikes_out + bikes_in)                                     AS trips_in_and_out
FROM bike_moves_hourly
JOIN stations USING (station_id)
GROUP BY station_id, station, city
HAVING max(day) - min(day) < 300
ORDER BY trips_in_and_out DESC, station COLLATE "C";
\o
