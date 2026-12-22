-- Writes docs/data.js, the only file the map page reads. It holds averages per
-- station and hour, never single trips.
\pset format unaligned
\pset tuples_only on
\o docs/data.js
SELECT 'const DATA = ' || json_build_object(
    -- name, city, lat, lng, then for each season and kind of day the number of
    -- bikes in or out a day and the running level for hours 0 to 23
    'stations', (
        SELECT json_agg(json_build_array(station, city, round(lat::numeric, 5), round(lng::numeric, 5), profiles)
                        ORDER BY station_id)
        FROM (
            SELECT station_id, json_object_agg(season || CASE WHEN is_weekday THEN '1' ELSE '0' END,
                                               json_build_array(per_day, levels)
                                               ORDER BY season, is_weekday) AS profiles
            FROM (
                SELECT station_id, season, is_weekday,
                       round(sum(moves))                       AS per_day,
                       json_agg(round(level, 1) ORDER BY hour) AS levels
                FROM station_profile
                GROUP BY station_id, season, is_weekday
            ) p
            GROUP BY station_id
        ) y
        JOIN stations USING (station_id)),
    -- Grove St PATH: morning gain on every weekday of the year
    'grove', (
        SELECT json_agg(json_build_array(day, gain) ORDER BY day)
        FROM morning_gain
        WHERE station = 'Grove St PATH'),
    'swing', (
        SELECT json_agg(json_build_array(station, round(swing), round(left_at_midnight, 1)) ORDER BY swing DESC)
        FROM (SELECT * FROM station_swing ORDER BY swing DESC LIMIT 7) s),
    'drift', (
        SELECT json_agg(json_build_array(station, round(bikes_per_day, 1)) ORDER BY round(bikes_per_day, 1), station COLLATE "C")
        FROM (SELECT * FROM station_drift ORDER BY bikes_per_day LIMIT 6) d),
    'routes', (
        SELECT json_agg(json_build_array(round(a.lat::numeric, 5), round(a.lng::numeric, 5),
                                         round(b.lat::numeric, 5), round(b.lng::numeric, 5), trips)
                        ORDER BY trips DESC, station_a, station_b)
        FROM (SELECT * FROM connections ORDER BY trips DESC, station_a, station_b LIMIT 250) c
        JOIN stations a ON a.station_id = c.station_a
        JOIN stations b ON b.station_id = c.station_b),
    'electric', (
        SELECT json_agg(json_build_array(route_length, classic_minutes, electric_minutes, time_saved_pct)
                        ORDER BY sort_order)
        FROM electric_time_saved
        WHERE sort_order < 9),
    'days', (SELECT json_agg(trips ORDER BY day) FROM daily_trips),
    'hours', (
        SELECT json_agg(json_build_array(is_weekday, hour, member_trips, casual_trips) ORDER BY is_weekday, hour)
        FROM trips_per_hour)
) || ';';
\o
\pset tuples_only off
