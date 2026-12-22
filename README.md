# Where do the bikes go?

Bike share only works if there's a bike where you start and a free dock where you finish. I used PostgreSQL to find where that breaks down in Jersey City and Hoboken, with 985,000 real Citi Bike trips from December 2025 to November 2026.

![Map of stations that have gained or lost bikes by 10 AM](docs/preview.png)

**Open `docs/index.html` in a browser for the interactive map.** Press Play to watch an average day go by, or pick another season.

## What I found

Station numbers are averages for fall 2026 (September to November), the newest full season.

- **Grove St PATH is the station to plan around.** By 10 AM on a weekday it holds about 80 more bikes than at midnight. It gains 77 between 6 and 10 AM and loses 68 between 4 and 8 PM.
- **The average hides the busy days.** One weekday in ten, Grove St gained 104 bikes or more in the morning. One in ten, it gained 34 or fewer.
- **Big swings mostly undo themselves.** Grove St swings by 91 bikes in a day and is only about 4 above where it started by midnight. River St & 1 St swings by 69.
- **Small leaks don't.** Oakland Ave gets back 24% fewer bikes than it sends out, about 6 a day. The six stations with the largest losses lose about 21 bikes a day between them. River St & 1 St goes the other way and gains about 9.
- **Electric bikes are 25% faster on the same route**, and the gain grows with distance: 14% under half a mile, 34% from 1.5 miles up. They make up 63% of trips.
- **Demand is seasonal.** February had 23% of October's trips. Members made 86% of trips in January and 72% in August.
- **The longest slump lasted eight days**, from January 25 to February 1, with trips 78% below the usual level. February 23 had no trips at all.

![Stations that need space and stations that need a refill](docs/preview-balance.png)

![Trips per day over the year](docs/preview-year.png)

## What I'd do with this

1. Add space at Grove St PATH and River St & 1 St, with extra docks or a staffed parking area until about 4 PM. Trucking bikes away in the morning would leave the evening riders short. I'd plan for the busy days, around 104 bikes at Grove St, and not for the average.
2. Put the six losing stations on a regular refill route, starting with Oakland Ave, and collect bikes from River St & 1 St.
3. Schedule heavy bike maintenance for January and February, when far fewer bikes are needed.

## How it's built

| File | What it does |
|---|---|
| `load.sh` | Downloads each monthly file and loads it |
| `sql/01_tables.sql` | Trips, split into one partition per month, and a load log |
| `sql/02_load_month.sql` | Loads one file in one transaction and logs what was left out |
| `sql/03_marts.sql` | Stations, bikes in and out by hour, an average day per season, trips per day |
| `sql/04_demand.sql` | Trips by month, hour and rider type |
| `sql/05_quiet_days.sql` | Runs of very low demand |
| `sql/06_station_balance.sql` | Which stations fill up, which recover by midnight and which keep losing bikes |
| `sql/07_electric_vs_classic.sql` | Time saved on the same route |
| `sql/08_routes.sql` | Busiest connections in both directions |
| `sql/09_checks.sql` | Stops the run if the numbers don't add up |
| `sql/10_map_data.sql` | Writes the data for the map page |

A few choices worth explaining:

- **Loading a month twice is safe.** Its old rows are removed first, in the same transaction. If Citi Bike corrects a file, `./load.sh 202611` replaces just that month.
- **Every row is accounted for.** `load_log` shows how many rows each file had, how many were loaded, and why the rest weren't. That's how I found that all 18 trips that "end before they start" fall in the hour when the clocks went back on November 1.
- **Trips are partitioned by month.** A query about October reads only October.
- **Averages count only the days a station was open.** River St & Newark St closed on July 31 and a new station opened by Hoboken Terminal the same day. Dividing by the whole year would make both look quieter than they were. `results/08_openings_and_closings.csv` lists every change like this.
- **Station balances are stored by the hour.** The analysis and the map read that small table instead of going through a million trips each time.

Techniques used: partitioning, repeatable loads, gaps and islands, running totals, percentiles, haversine distance, `ROLLUP`, JSON output.

## Run it

You need PostgreSQL 14 or newer, `curl` and `unzip` (on Windows, use WSL). From the project folder:

```
createdb bikes
./load.sh
psql -d bikes -f run_all.sql
```

The download is about 35 MB. The second step loads twelve months, and the third rewrites `results/` and the map's data.

## Data and limits

- Source: [Citi Bike system data](https://citibikenyc.com/system-data), the Jersey City files. Their [terms](https://ride.citibikenyc.com/data-sharing-policy) don't allow re-publishing the dataset, so the trips aren't in this repository and the script downloads them. Only averages and totals are here. This project isn't connected to Citi Bike.
- 2,086 of 987,285 rows aren't counted: 2,050 trips over three hours, 18 that ended before they started, 16 that were in two files and 2 from before December.
- The Jersey City files hold only trips that start there. Station balances leave out trips to New York, because the ones coming back are in a different file.
- There's no data on how many bikes or docks a station has, or on when trucks move bikes. The balances show what riders do, not when a station was actually empty.
- The quiet spells aren't matched to weather or holidays. Adding daily weather would be the next step.
