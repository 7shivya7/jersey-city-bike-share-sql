-- Stops the run if the numbers don't hold together.
SET search_path = bikes;

DO $$
BEGIN
    ASSERT (SELECT count(*) FROM load_log) = 12, 'expected twelve monthly files';

    ASSERT (SELECT count(*) FROM load_log
            WHERE rows_in_file <> ended_before_start + over_3_hours + outside_year
                                  + already_loaded + loaded) = 0,
           'load_log: some rows are not accounted for';

    ASSERT (SELECT sum(loaded) FROM load_log) = (SELECT count(*) FROM trips),
           'load_log does not match trips';

    ASSERT (SELECT count(*) FROM trips) = (SELECT count(DISTINCT ride_id) FROM trips),
           'a ride was loaded twice';

    ASSERT (SELECT sum(trips) FROM daily_trips) = (SELECT count(*) FROM trips),
           'daily_trips does not match trips';

    -- every local trip takes one bike out and brings one in
    ASSERT (SELECT sum(bikes_in) - sum(bikes_out) FROM bike_moves_hourly) = 0,
           'bikes in and out do not cancel';

    -- no station can be averaged over more days than a season has
    ASSERT (SELECT max(days) FROM station_profile WHERE is_weekday) <= 66,
           'station_profile: more weekdays than a season has';

    RAISE NOTICE 'All checks passed';
END $$;
