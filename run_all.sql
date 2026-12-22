-- Builds the marts and writes results/ and docs/data.js. Run ./load.sh first.
-- Usage, from the project folder:  psql -d bikes -f run_all.sql
\set ON_ERROR_STOP on
\set QUIET on
SET client_min_messages = warning;
SET search_path = bikes;

\i sql/03_marts.sql

SET client_min_messages = notice;
\i sql/09_checks.sql
SET client_min_messages = warning;

\pset format csv
\i sql/04_demand.sql
\i sql/05_quiet_days.sql
\i sql/06_station_balance.sql
\i sql/07_electric_vs_classic.sql
\i sql/08_routes.sql
\i sql/10_headline_numbers.sql
\i sql/11_map_data.sql
