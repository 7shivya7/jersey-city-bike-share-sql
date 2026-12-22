-- The numbers in the README and the map text that no other file in results/
-- shows directly, so that each one can be looked up.
\o results/11_headline_numbers.csv
WITH trip_totals AS (
    SELECT count(*) AS trips, avg(is_electric::int) AS electric_share
    FROM trips
),
files AS (
    SELECT sum(rows_in_file) AS rows_in_files, sum(rows_in_file - loaded) AS left_out
    FROM load_log
)
SELECT n.what, n.value
FROM trip_totals t
CROSS JOIN files f
CROSS JOIN LATERAL (VALUES
    (1, 'Rows in the twelve files',                                  f.rows_in_files::numeric),
    (2, 'Rows left out',                                             f.left_out),
    (3, 'Trips counted',                                             t.trips),
    (4, 'Trips on electric bikes, percent',                          round(100 * t.electric_share, 1)),
    (5, 'Grove St PATH, bikes gained since midnight by 10 AM, fall weekday',
        (SELECT round(level, 1) FROM station_profile JOIN stations USING (station_id)
         WHERE station = 'Grove St PATH' AND season = 'fall' AND is_weekday AND hour = 9)),
    (6, 'Six stations that lose most, bikes per day together, fall',
        (SELECT round(sum(bikes_per_day), 1)
         FROM (SELECT bikes_per_day FROM station_drift ORDER BY bikes_per_day LIMIT 6) d))
) AS n (position, what, value)
ORDER BY n.position;
\o
