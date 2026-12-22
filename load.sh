#!/usr/bin/env bash
# Downloads the monthly Citi Bike files for Jersey City and loads them.
#
#   ./load.sh              all twelve months, December 2025 to November 2026
#   ./load.sh 202611       only these months, for example to reload one
#
# Uses the database in $PGDATABASE, or "bikes".
set -euo pipefail
cd "$(dirname "$0")"
export PGDATABASE="${PGDATABASE:-bikes}"
mkdir -p data

base="https://s3.amazonaws.com/tripdata"
months=("$@")
if [ ${#months[@]} -eq 0 ]; then
    months=(202512 2026{01,02,03,04,05,06,07,08,09,10,11})
    psql -q -v ON_ERROR_STOP=1 -c 'SET client_min_messages = warning' -f sql/01_tables.sql
fi

for m in "${months[@]}"; do
    zip="data/JC-$m.zip"
    if [ ! -s "$zip" ]; then
        # Citi Bike isn't consistent about the file ending, so try both.
        curl -fsS -o "$zip.part" "$base/JC-$m-citibike-tripdata.csv.zip" 2>/dev/null ||
            curl -fsS -o "$zip.part" "$base/JC-$m-citibike-tripdata.zip"
        mv "$zip.part" "$zip"
    fi
    unzip -p "$zip" "JC-$m-*.csv" | psql -q -v month="${m:0:4}-${m:4:2}-01" -f sql/02_load_month.sql
    echo "Loaded $m"
done
