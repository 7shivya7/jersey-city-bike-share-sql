-- Q2. Which days did demand collapse, and for how long?
-- Every day is compared with the average of the 28 days before it.
SET search_path = bikes;

\o results/03_quiet_spells.csv
WITH compared AS (
    SELECT day, trips,
           avg(trips) OVER last28   AS usual,
           count(*)   OVER last28   AS days_of_history
    FROM daily_trips
    WINDOW last28 AS (ORDER BY day ROWS BETWEEN 28 PRECEDING AND 1 PRECEDING)
),
quiet AS (
    -- Date minus row number stays the same while days are consecutive, which
    -- gives each run of quiet days its own label.
    SELECT day, trips, usual,
           day - (row_number() OVER (ORDER BY day))::int AS spell
    FROM compared
    WHERE days_of_history = 28
      AND trips < 0.5 * usual
)
SELECT min(day)                                    AS first_day,
       max(day)                                    AS last_day,
       count(*)                                    AS days,
       sum(trips)                                  AS trips,
       round(sum(usual))                           AS usual_trips,
       round(100 * (1 - sum(trips) / sum(usual)))  AS pct_below_usual,
       min(trips)                                  AS lowest_day
FROM quiet
GROUP BY spell
ORDER BY first_day;
\o
