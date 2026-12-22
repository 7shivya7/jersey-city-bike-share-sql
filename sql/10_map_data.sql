-- Writes docs/data.js, the only file the map page reads. It holds averages per
-- station and hour, never single trips.
SET search_path = bikes;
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
        FROM (
            SELECT m.day, coalesce(sum(bikes_in - bikes_out) FILTER (WHERE hour BETWEEN 6 AND 9), 0) AS gain
            FROM bike_moves_hourly m
            JOIN stations USING (station_id)
            WHERE station = 'Grove St PATH' AND m.is_weekday
              AND m.day <= DATE '2026-11-30'
            GROUP BY m.day
        ) g),
    -- the seven biggest weekday swings in the fall, as in results/05
    'swing', (
        SELECT json_agg(json_build_array(station, round(swing), round(left_at_midnight, 1)) ORDER BY swing DESC)
        FROM (
            SELECT station,
                   greatest(max(level), 0) - least(min(level), 0)     AS swing,
                   (array_agg(level ORDER BY hour DESC))[1]           AS left_at_midnight
            FROM station_profile
            JOIN stations USING (station_id)
            WHERE season = 'fall' AND is_weekday
            GROUP BY station_id, station
            ORDER BY swing DESC
            LIMIT 7
        ) w),
    -- the six stations that lose most bikes a day in the fall
    'drift', (
        SELECT json_agg(json_build_array(station, per_day) ORDER BY per_day, station)
        FROM (
            SELECT station, round(sum(bikes_in - bikes_out)::numeric / 91, 1) AS per_day
            FROM bike_moves_hourly
            JOIN stations USING (station_id)
            WHERE day BETWEEN DATE '2026-09-01' AND DATE '2026-11-30'
            GROUP BY station_id, station
            ORDER BY 2, 1
            LIMIT 6
        ) d),
    'routes', (
        SELECT json_agg(json_build_array(round(a.lat::numeric, 5), round(a.lng::numeric, 5),
                                         round(b.lat::numeric, 5), round(b.lng::numeric, 5), r.trips)
                        ORDER BY r.trips DESC, r.a_id, r.b_id)
        FROM (
            SELECT least(start_station_id, end_station_id) AS a_id,
                   greatest(start_station_id, end_station_id) AS b_id, count(*) AS trips
            FROM trips
            WHERE start_station_id <> end_station_id
            GROUP BY 1, 2
            ORDER BY trips DESC, a_id, b_id
            LIMIT 250
        ) r
        JOIN stations a ON a.station_id = r.a_id
        JOIN stations b ON b.station_id = r.b_id),
    'electric', (
        SELECT json_agg(json_build_array(route_length, classic_minutes, electric_minutes, time_saved_pct)
                        ORDER BY sort_order)
        FROM electric_time_saved
        WHERE sort_order < 9),
    'days', (SELECT json_agg(trips ORDER BY day) FROM daily_trips),
    'hours', (
        SELECT json_agg(json_build_array(is_weekday, hour, members, casual) ORDER BY is_weekday, hour)
        FROM (
            SELECT d.is_weekday, extract(hour FROM started_at)::int AS hour,
                   round(count(*) FILTER (WHERE is_member)::numeric     / n.days, 1) AS members,
                   round(count(*) FILTER (WHERE NOT is_member)::numeric / n.days, 1) AS casual
            FROM trips t
            JOIN daily_trips d ON d.day = t.started_at::date
            JOIN (SELECT is_weekday, count(*) AS days FROM daily_trips GROUP BY 1) n USING (is_weekday)
            GROUP BY 1, 2, n.days
        ) h)
) || ';';
\o
\pset tuples_only off
