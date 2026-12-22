-- Q1. When do people ride, and who are they?
SET search_path = bikes;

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

-- Average trips per hour, for a normal weekday and weekend day.
\o results/02_hourly.csv
SELECT CASE WHEN d.is_weekday THEN 'Weekday' ELSE 'Weekend' END AS day_type,
       extract(hour FROM t.started_at)::int                     AS start_hour,
       round(count(*) FILTER (WHERE t.is_member)::numeric     / n.days, 1) AS member_trips,
       round(count(*) FILTER (WHERE NOT t.is_member)::numeric / n.days, 1) AS casual_trips
FROM trips t
JOIN daily_trips d ON d.day = t.started_at::date
JOIN (SELECT is_weekday, count(*) AS days FROM daily_trips GROUP BY 1) n
  ON n.is_weekday = d.is_weekday
GROUP BY d.is_weekday, start_hour, n.days
ORDER BY day_type, start_hour;
\o
