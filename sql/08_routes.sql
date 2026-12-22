-- Q5. What are the busiest connections, and are they balanced both ways?
-- least/greatest puts trips from A to B and from B to A in the same row.
CREATE TABLE connections AS
SELECT least(start_station_id, end_station_id)                    AS station_a,
       greatest(start_station_id, end_station_id)                 AS station_b,
       count(*) FILTER (WHERE start_station_id < end_station_id)  AS a_to_b,
       count(*) FILTER (WHERE start_station_id > end_station_id)  AS b_to_a,
       count(*)                                                   AS trips
FROM trips
WHERE start_station_id <> end_station_id
  AND end_station_id IN (SELECT station_id FROM stations)
GROUP BY 1, 2;

\o results/10_busiest_connections.csv
SELECT a.station                                              AS station_a,
       b.station                                              AS station_b,
       a_to_b,
       b_to_a,
       trips,
       round(100.0 * greatest(a_to_b, b_to_a) / trips, 1)     AS busier_direction_pct
FROM connections c
JOIN stations a ON a.station_id = c.station_a
JOIN stations b ON b.station_id = c.station_b
ORDER BY trips DESC, station_a, station_b
LIMIT 10;
\o
