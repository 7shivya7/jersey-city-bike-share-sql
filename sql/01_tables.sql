-- Run once. Trips are split into one partition per month, so a query about
-- October only reads October, and a month can be reloaded without touching the
-- others.
DROP SCHEMA IF EXISTS bikes CASCADE;
CREATE SCHEMA bikes;
SET search_path = bikes;

CREATE TABLE trips (
    ride_id           text      NOT NULL,
    started_at        timestamp NOT NULL,
    ended_at          timestamp NOT NULL,
    start_station_id  text,
    end_station_id    text,
    is_electric       boolean   NOT NULL,
    is_member         boolean   NOT NULL,
    minutes           real GENERATED ALWAYS AS (extract(epoch FROM ended_at - started_at) / 60) STORED,
    source_month      date      NOT NULL,          -- which file the row came from
    PRIMARY KEY (ride_id, started_at)              -- must include the partition column
) PARTITION BY RANGE (started_at);

-- One row per station, per file. Names and positions shift a little during the
-- year, so 03_marts.sql picks one from these.
CREATE TABLE station_sightings (
    source_month  date NOT NULL,
    station_id    text NOT NULL,
    station       text NOT NULL,
    trips         int  NOT NULL,
    lat           double precision NOT NULL,
    lng           double precision NOT NULL,
    PRIMARY KEY (source_month, station_id, station)
);

-- What happened to every row of every file.
CREATE TABLE load_log (
    source_month        date PRIMARY KEY,
    rows_in_file        int NOT NULL,
    ended_before_start  int NOT NULL,
    over_3_hours        int NOT NULL,
    outside_year        int NOT NULL,
    already_loaded      int NOT NULL,
    loaded              int NOT NULL,
    loaded_at           timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE m date;
BEGIN
    FOR m IN SELECT generate_series(DATE '2025-12-01', DATE '2026-11-01', INTERVAL '1 month') LOOP
        EXECUTE format('CREATE TABLE trips_%s PARTITION OF trips FOR VALUES FROM (%L) TO (%L)',
                       to_char(m, 'YYYY_MM'), m, (m + INTERVAL '1 month')::date);
    END LOOP;
END $$;

-- The station queries go from a station to its trips, in both directions.
CREATE INDEX ON trips (start_station_id, end_station_id);
CREATE INDEX ON trips (end_station_id);
