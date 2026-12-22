-- Q4. How much time does an electric bike save?
-- Compared on the same route in the same direction, so a longer average trip on
-- one kind of bike can't skew it. Routes need 30 trips on each kind.
SET search_path = bikes;

DROP TABLE IF EXISTS electric_time_saved;
CREATE TABLE electric_time_saved AS
WITH routes AS (
    SELECT start_station_id, end_station_id,
           count(*)                                                                     AS trips,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY minutes) FILTER (WHERE is_electric)     AS electric_min,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY minutes) FILTER (WHERE NOT is_electric) AS classic_min
    FROM trips
    WHERE start_station_id <> end_station_id
    GROUP BY start_station_id, end_station_id
    HAVING count(*) FILTER (WHERE is_electric) >= 30
       AND count(*) FILTER (WHERE NOT is_electric) >= 30
),
with_distance AS (
    -- straight-line distance in miles (haversine formula)
    SELECT r.*,
           3958.8 * 2 * asin(sqrt(
               sin(radians(b.lat - a.lat) / 2) ^ 2
               + cos(radians(a.lat)) * cos(radians(b.lat)) * sin(radians(b.lng - a.lng) / 2) ^ 2
           )) AS miles
    FROM routes r
    JOIN stations a ON a.station_id = r.start_station_id
    JOIN stations b ON b.station_id = r.end_station_id
),
banded AS (
    SELECT *, CASE WHEN miles < 0.5 THEN 1 WHEN miles < 1 THEN 2 WHEN miles < 1.5 THEN 3 ELSE 4 END AS band
    FROM with_distance
)
SELECT CASE WHEN grouping(band) = 1 THEN 'All routes'
            ELSE (ARRAY['Under 0.5 miles', '0.5 to 1 mile', '1 to 1.5 miles', '1.5 miles or more'])[band]
       END                                                                      AS route_length,
       coalesce(band, 9)                                                        AS sort_order,
       count(*)                                                                 AS routes,
       sum(trips)                                                               AS trips,
       round((sum(classic_min  * trips) / sum(trips))::numeric, 1)              AS classic_minutes,
       round((sum(electric_min * trips) / sum(trips))::numeric, 1)              AS electric_minutes,
       round((100 * (1 - sum(electric_min * trips) / sum(classic_min * trips)))::numeric) AS time_saved_pct,
       round(100 * avg((electric_min < classic_min)::int))                      AS pct_routes_electric_faster
FROM banded
GROUP BY ROLLUP (band);

\o results/09_electric_time_saved.csv
SELECT route_length, routes, trips, classic_minutes, electric_minutes,
       time_saved_pct, pct_routes_electric_faster
FROM electric_time_saved
ORDER BY sort_order;
\o
