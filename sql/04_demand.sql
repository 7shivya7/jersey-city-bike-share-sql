-- Q1. When do people ride, and who are they?
\o results/01_monthly.csv
WITH monthly AS (
    SELECT date_trunc('month', started_at)::date       AS month,
           count(*)                                    AS trips,
           avg(is_member::int)                         AS member_share,
           avg(is_electric::int)                       AS electric_share,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY minutes) AS median_minutes
    FROM trips
    GROUP BY 1
)
SELECT month,
       trips,
       round(trips::numeric / extract(day FROM month + INTERVAL '1 month - 1 day')) AS trips_per_day,
       round(100.0 * trips / max(trips) OVER (), 1)    AS pct_of_busiest_month,
       round(100 * member_share, 1)                    AS member_pct,
       round(100 * electric_share, 1)                  AS electric_pct,
       round(median_minutes::numeric, 1)               AS median_minutes
FROM monthly
ORDER BY month;
\o

-- Average trips per hour, for a normal weekday and weekend day.
CREATE TABLE trips_per_hour AS
SELECT d.is_weekday,
       extract(hour FROM t.started_at)::int                                AS hour,
       round(count(*) FILTER (WHERE t.is_member)::numeric     / n.days, 1) AS member_trips,
       round(count(*) FILTER (WHERE NOT t.is_member)::numeric / n.days, 1) AS casual_trips
FROM trips t
JOIN daily_trips d ON d.day = t.started_at::date
JOIN (SELECT is_weekday, count(*) AS days FROM daily_trips GROUP BY is_weekday) n USING (is_weekday)
GROUP BY d.is_weekday, hour, n.days;

\o results/02_hourly.csv
SELECT CASE WHEN is_weekday THEN 'Weekday' ELSE 'Weekend' END AS day_type,
       hour AS start_hour, member_trips, casual_trips
FROM trips_per_hour
ORDER BY day_type, start_hour;
\o
