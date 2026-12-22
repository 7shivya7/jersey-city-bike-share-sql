-- Q5. What are the busiest connections, and are they balanced both ways?
SET search_path = bikes;

\o results/10_busiest_connections.csv
WITH pairs AS (
    -- least/greatest puts A to B and B to A in the same group
    SELECT least(start_station_id, end_station_id)     AS a,
           greatest(start_station_id, end_station_id)  AS b,
           count(*) FILTER (WHERE start_station_id < end_station_id) AS a_to_b,
           count(*) FILTER (WHERE start_station_id > end_station_id) AS b_to_a
    FROM trips
    JOIN stations e ON e.station_id = trips.end_station_id
    WHERE start_station_id <> end_station_id
    GROUP BY 1, 2
)
SELECT sa.station                                              AS station_a,
       sb.station                                              AS station_b,
       a_to_b,
       b_to_a,
       a_to_b + b_to_a                                         AS trips,
       round(100.0 * greatest(a_to_b, b_to_a) / (a_to_b + b_to_a), 1) AS busier_direction_pct
FROM pairs
JOIN stations sa ON sa.station_id = a
JOIN stations sb ON sb.station_id = b
ORDER BY trips DESC
LIMIT 10;
\o
