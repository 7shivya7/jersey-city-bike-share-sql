# Where do the bikes go?

[![Rebuild](https://github.com/7shivya7/jersey-city-bike-share-sql/actions/workflows/rebuild.yml/badge.svg)](https://github.com/7shivya7/jersey-city-bike-share-sql/actions/workflows/rebuild.yml)

Bike share only works if there's a bike where you start and a free dock where you finish. I used PostgreSQL to find where that breaks down in Jersey City and Hoboken, with 985,000 real Citi Bike trips from December 2025 to November 2026.

![Map of stations that have gained or lost bikes by 10 AM](docs/preview.png)

**Open `docs/index.html` in a browser for the interactive map.** Press Play to watch an average day go by, or pick another season.

## What I used

| | |
|---|---|
| Type of project | Data engineering and analysis: monthly data loading, a partitioned database and an interactive map |
| Languages | SQL (PostgreSQL), HTML, CSS and JavaScript for the page, Bash for the download script |
| Database | PostgreSQL. Written on version 16, needs 14 or newer |
| Tools | `psql`, `curl` and `unzip` to run it, Git and GitHub |
| Charts | Drawn as SVG in plain JavaScript, with no chart library. Fonts come from Google Fonts |

## What I found

Station numbers are averages for fall 2026 (September to November), the newest full season.

- **Grove St PATH is the station to plan around.** By 10 AM on a weekday it holds about 80 more bikes than at midnight. It gains 77 between 6 and 10 AM and loses 68 between 4 and 8 PM.
- **The average hides the busy days.** One weekday in ten, Grove St gained 104 bikes or more in the morning. One in ten, it gained 34 or fewer.
- **Big swings mostly undo themselves.** Grove St swings by 91 bikes in a day and is only about 4 above where it started by midnight. River St & 1 St swings by 69.
- **Small leaks don't.** Oakland Ave gets back 24% fewer bikes than it sends out, about 6 a day. The six stations with the largest losses lose about 21 bikes a day between them. River St & 1 St goes the other way and gains about 9.
- **Electric bikes take 25% less time on the same route**, and the saving grows with distance: 14% under half a mile, 34% from 1.5 miles up. They make up 63% of trips.
- **Demand is seasonal.** February had 23% of October's trips. Members made 86% of trips in January and 72% in August.
- **The longest slump lasted eight days**, from January 25 to February 1, with trips 78% below the usual level. February 23 has no trips at all in the data.

![Stations that need space and stations that need a refill](docs/preview-balance.png)

![Trips per day over the year](docs/preview-year.png)

## What I'd do with this

1. Add space at Grove St PATH and River St & 1 St, with extra docks or a staffed parking area until about 4 PM. Trucking bikes away in the morning could leave the evening riders short. The data has no dock counts, so I'd check those first. I'd plan for the busy days, around 104 bikes at Grove St, and not for the average.
2. Put the six losing stations on a regular refill route, starting with Oakland Ave, and collect bikes from River St & 1 St.
3. Schedule heavy bike maintenance for January and February, when far fewer bikes are needed.

## Where each number comes from

Every number above can be looked up in a file that the SQL writes. Running the project again gives the same files.

| Finding | Result | SQL |
|---|---|---|
| Trips, electric share, 80 bikes by 10 AM, 21 bikes a day | `results/11_headline_numbers.csv` | `sql/10_headline_numbers.sql` |
| Grove St, morning and evening | `results/04_commute_flow.csv` | `sql/06_station_balance.sql` |
| Busy and quiet days at Grove St | `results/07_morning_gain_spread.csv` | `sql/06_station_balance.sql` |
| Swings that undo themselves | `results/05_swing_and_recovery.csv` | `sql/06_station_balance.sql` |
| Stations that keep losing bikes | `results/06_daily_drift.csv` | `sql/06_station_balance.sql` |
| Time saved by electric bikes | `results/09_electric_time_saved.csv` | `sql/07_electric_vs_classic.sql` |
| Seasons and members | `results/01_monthly.csv` | `sql/04_demand.sql` |
| The eight-day slump | `results/03_quiet_spells.csv` | `sql/05_quiet_days.sql` |

These are patterns in one year of trips. They show what riders did, not why. The recommendations are judgment calls.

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
| `sql/10_headline_numbers.sql` | Writes the totals quoted here, so they can be looked up |
| `sql/11_map_data.sql` | Writes the data for the map page |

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

### Can anyone rebuild it?

Yes. Nothing depends on my computer. **No approval or account is needed, but you do need an internet connection.** The trips can't be stored here, so `load.sh` downloads them from Citi Bike's public files. If Citi Bike moves or corrects those files, the download could stop working or the numbers could change slightly. Those files aren't mine to control.

GitHub also rebuilds the project on a clean machine after every change, with PostgreSQL 14, 16 and 18, and fails if any result comes out different. The badge at the top shows the latest run.

## Data and limits

- Source: [Citi Bike system data](https://citibikenyc.com/system-data), the Jersey City files. Their [terms](https://ride.citibikenyc.com/data-sharing-policy) don't allow re-publishing the dataset, so the trips aren't in this repository and the script downloads them. Only averages and totals are here. This project isn't connected to Citi Bike.
- 2,086 of 987,285 rows aren't counted: 2,050 trips over three hours, 18 that ended before they started, 16 that were in two files and 2 from before December.
- The Jersey City files hold only trips that start there. Station balances leave out trips to New York, because the ones coming back are in a different file.
- There's no data on how many bikes or docks a station has, or on when trucks move bikes. The balances show what riders do, not when a station was actually empty.
- The quiet spells aren't matched to weather or holidays. Adding daily weather would be the next step.

## Can this be reused?

**The trip data can't be republished, and the results are for non-commercial use only.** Citi Bike's [data policy](https://ride.citibikenyc.com/data-sharing-policy) doesn't allow anyone to share the trips as a dataset of their own, and it allows analyses like this one only for non-commercial purposes. That covers `results/`, `docs/data.js` and the pictures here. To get the trips, run `load.sh`, which downloads them from Citi Bike.

The results describe one year in Jersey City and Hoboken. Please don't apply them to other cities or years.

## Credit

If you use this code or refer to it, you need to credit me and link to this repository:

> Shivya Kalra (7shivya7). *Where do the bikes go?* 2026. https://github.com/7shivya7/jersey-city-bike-share-sql

This covers what's in this repository: the SQL, the script, the map and the write-up. The trip data stays under Citi Bike's terms, described above.
