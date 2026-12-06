# Cycling Stats — Application Map

> Source: `cycling_stats_source.zip` uploaded for codebase mapping.
> Status: Working technical reference based on the uploaded source archive, `run_sync.py`, and a live PostgreSQL schema-only export. Runtime behaviour and database contents are not fully verified.
> Security: This document intentionally excludes credentials and secret values.

## 1. Executive overview

The application is a Flask-based cycling analytics platform backed by PostgreSQL. It ingests activity data from Strava, stores activity summaries and second-by-second streams, calculates derived performance metrics, maintains a daily fitness/load history, and provides a web-based AI coaching interface powered by Google Gemini through Vertex AI.

The main analytical pipeline is:

```text
Strava API
   |
   v
Activity summaries + laps + streams
   |
   v
PostgreSQL
   |
   v
core.processor.process_activity_metrics()
   |
   +--> Per-activity performance metrics
   |
   +--> Training stress score (power-based or HR fallback)
   |
   +--> Activity classification and power/HR zone time
   |
   v
core.analysis.sync_daily_fitness()
   |
   v
Daily TSS / CTL / ATL / TSB history
   |
   v
core.coach.gather_coach_context()
   |
   v
Compact JSON athlete context
   |
   v
Google Gemini (Vertex AI)
   |
   v
Stored coaching advice + web UI
```

## 2. Main modules and responsibilities

| File | Responsibility |
|---|---|
| `app.py` | Flask application entry point (small wrapper; inspect alongside deployment configuration) |
| `core/strava_api.py` | Strava OAuth token refresh, athlete/activity retrieval, stream synchronization |
| `core/database.py` | PostgreSQL connection, generic query helpers, persistence, user settings, stream and activity storage |
| `core/processor.py` | Main per-activity analytics pipeline; resolves FTP/HR/LTHR baselines and stores derived metrics |
| `core/analysis.py` | Mathematical functions, zone calculations, CTL/ATL/TSB recomputation, performance summaries and ride classification |
| `core/crawl_backfill.py` | Finds and loads missing activity data from Strava |
| `core/crawl_analytics.py` | Processes queued activities chronologically and refreshes daily fitness metrics |
| `core/queries.py` | Central collection of SQL statements for dashboards, performance, coaching and administration |
| `core/coach.py` | Builds the compact AI input context, calls Gemini, caches and stores responses |
| `core/laps.py` | Manual lap merging and resetting |
| `core/map_utils.py` | Activity map/polyline processing |
| `routes/main.py` | Main Flask pages, including dashboard, activity detail, performance, fitness, settings and coach pages |
| `routes/ops.py` | Operational endpoints: sync jobs, Strava webhook, lap operations and admin functions |
| `routes/api.py` | JSON API endpoints |
| `routes/auth.py` | Authentication/session protection |
| `static/ai_setting.py` | Gemini system instructions, workout templates, safety/prescription rules and debug response |
| `templates/coach.html`, `templates/coach_content.html` | Web UI for AI coaching |
| `schema.sql` | PostgreSQL schema dump included in the archive; appears incomplete relative to current application code |

### Important missing source files

The archive does not contain `run_sync.py`, although `routes/ops.py` launches it for activity synchronization. The archive also excludes the runtime logs and database dump, which is appropriate.

`config.py` was present in the uploaded ZIP even though it was intended to be excluded. Do not redistribute that ZIP.

## 3. Data ingestion and storage

### Strava ingestion

`core/strava_api.py`:
- Uses Strava OAuth credentials and refresh tokens.
- Prefers stored user tokens from PostgreSQL.
- Refreshes tokens when they are within five minutes of expiry.
- Fetches athlete data and activity details/lists.
- Fetches activity streams using Strava stream keys: `time`, `distance`, `velocity_smooth`, `heartrate`, `cadence`, `watts`, `temp`, `moving`, and `altitude`.
- Stores stream arrays in PostgreSQL.
- Marks activities as missing streams when Strava returns HTTP 404.

`core/database.py`:
- Stores activity summaries and raw Strava JSON.
- Stores activity streams as PostgreSQL arrays; latitude/longitude data is JSONB.
- Stores laps and user token/profile information.
- Uses `strava_id` as the activity identifier and relationship key.

There is also a targeted timezone correction in `save_db_activities()` for the owner's Zwift `VirtualRide` activities incorrectly tagged with the Jakarta timezone. It converts the UTC start time to `Europe/Prague`.

### Recalculation workflow

`core/crawl_analytics.py`:
1. Retrieves activities marked `needs_recalculation`.
2. Processes them in chronological order through `process_activity_metrics()`.
3. Clears the recalculation flag after successful processing.
4. Recomputes daily fitness from the earliest activity date processed.
5. Always refreshes the last three days of daily fitness data.

`core/processor.py` is the central activity analytics orchestrator.

## 4. Per-activity calculations

The following formulas are implemented in `core/analysis.py` and `core/processor.py`.

### Normalized-power-like weighted power

`calculate_weighted_power(watts_series)`:
- Requires at least 30 samples; otherwise returns zero.
- Calculates a rolling 30-sample average.
- Raises each rolling average to the fourth power.
- Takes the mean and fourth root.

Formula:

\[
NP_{app} = \left(\operatorname{mean}(\overline{P}_{30s}^{\,4})\right)^{1/4}
\]

This is an NP-equivalent implementation. It assumes the stream samples are one second apart.

### Peak efforts

`get_interval_bests()` calculates independent rolling-average maxima for power, HR and cadence.

Default intervals:
- Power/HR/cadence: 5 seconds, 1 minute, 5 minutes and 20 minutes.

The power curve additionally uses:
- 1, 2, 5, 10, 30, 60, 120, 300, 600, 900, 1200, 1800 and 3600 seconds.

These are rolling averages, not necessarily Strava's own best-effort records.

### FTP, maximum HR and LTHR detection

`resolve_adaptive_fitness()` uses historical activity analytics before the current ride date:

| Baseline | Detection method | Lookback |
|---|---|---:|
| FTP | Highest 20-minute power × 0.95 | 90 days |
| Max HR | Highest 5-second HR | 365 days |
| LTHR | Highest 20-minute HR | 90 days |

Only configured analytics activity types are considered (`Ride`, `VirtualRide` in the supplied config).

Fallback priority:
- FTP: historical detected value, then manual FTP, then configured default.
- Max HR: historical detected value, then manual max HR, then detected profile value, then configured default.
- LTHR: historical detected value, then manual LTHR, then 88% of the selected max HR.

The current ride can establish a new detected value. Manual settings take precedence for rides on or after the corresponding manual-setting update timestamp.

The supplied config contains defaults of FTP 200 W and max HR 190 bpm, plus FTP/HR lookback windows of 90/365 days. These are fallback/default parameters, not necessarily the athlete's current values.

### Intensity Factor and Training Stress Score

If power is available:

\[
IF = \frac{NP_{app}}{FTP}
\]

\[
TSS = \frac{duration_{seconds}\times NP_{app}\times IF}{FTP\times3600}\times100
\]

This is equivalent to `hours × IF² × 100`. Duration uses the activity's `moving_time` when available.

If power is unavailable but HR is available, the code uses an HR-based fallback:

\[
IF_{HR} = \frac{average\ HR}{max\ HR}
\]

\[
TSS_{HR} = hours \times IF_{HR}^{2}\times100
\]

This is an HR-derived stress estimate stored in the same `training_stress_score` field. It should be distinguished from power-based TSS in downstream analysis.

### Other per-activity metrics

| Metric | Implementation |
|---|---|
| Variability Index (VI) | `weighted_power / average_power` |
| Efficiency Factor (EF) | `weighted_power / average_HR` |
| Aerobic decoupling | Compares power/HR efficiency in first half vs second half |
| VAM | Maximum elevation gain over a 300-sample window, multiplied by 12 |
| Power/HR time in zones | Counts samples inside percentage-based zone boundaries stored in `training_zones` |
| Ride classification | Rule-based classification using IF, VI, power-zone time, duration and climbing density |

Aerobic decoupling:
- `EF1 = average_power_first_half / average_HR_first_half`
- `EF2 = average_power_second_half / average_HR_second_half`
- `decoupling = ((EF1 - EF2) / EF1) × 100`

The function docstring says values above 5% may indicate endurance/fatigue issues. The AI coaching instruction uses a stricter 10% flag threshold on longer Z2/endurance rides.

Ride classifications include:
- `intervals`
- `recovery`
- `threshold_tt`
- `tempo_ss`
- `long_endurance`
- `steady_endurance`
- `punchy_race`
- `hilly_aerobic`
- `mixed_general`
- `unclassified`

### Time in zones

`calculate_time_in_zones()` reads percentage-based definitions from the PostgreSQL `training_zones` table. Lower boundary is inclusive and upper boundary exclusive. The config file also contains default zone definitions, but the analysis functions shown use the database definitions.

## 5. Daily fitness model: TSS, CTL, ATL, TSB

`sync_daily_fitness()` rebuilds the daily fitness ledger from a specified start date through today.

It:
1. Seeds CTL and ATL from the previous available day, or zero if no prior record exists.
2. Generates a calendar row for every day, including rest days.
3. Sums all activity TSS per athlete/day.
4. Applies exponentially weighted moving averages.

Constants:
- CTL time constant: 42 days.
- ATL time constant: 7 days.

Update equations:

\[
CTL_t = CTL_{t-1} + (TSS_t - CTL_{t-1})(1-e^{-1/42})
\]

\[
ATL_t = ATL_{t-1} + (TSS_t - ATL_{t-1})(1-e^{-1/7})
\]

\[
TSB_t = CTL_t - ATL_t
\]

The application stores daily `tss`, `ctl`, `atl`, and `tsb` in `athlete_daily_metrics`.

These are the application's own training-load calculations. They should be treated as the authoritative app methodology when analysing this app's history, rather than silently substituting another platform's CTL/ATL definitions.

## 6. Existing AI coaching pipeline

### Context assembly

`core/coach.py:gather_coach_context()` builds a compact JSON payload from PostgreSQL.

Defaults:
- `history_days=16`
- `query_days=28`
- `full_detail_limit=8`

Payload fields:
- `metadata`: analysis date and history window.
- `athlete_profile`: FTP, max HR and LTHR from manual/detected user settings.
- `fitness_summary`: current CTL, current TSB, minimum TSB in the analysis window, 7-day ramp estimate, this/previous period TSS and workload delta.
- `fitness_trend`: daily CTL/ATL/TSB records for the selected history window.
- `recent_activities`: date, name, type, TSS, intensity and duration; up to the first eight recent activities also include decoupling, EF, VI, power/HR time in zones and laps.

`_strip_zeros()` removes zero, `None` and empty-dictionary values from nested metric dictionaries to reduce prompt size.

### AI call and caching

`get_coaching_advice()`:
1. Finds the latest activity.
2. Checks `coach_advice` for an existing response for the same athlete, latest activity and calendar date.
3. If not cached, builds the context.
4. Adds `current_goal`, current date and weekday.
5. Sends the context to Google Gemini using Vertex AI.
6. Requests JSON output.
7. Stores the response, model name, system instruction, prompt and context JSON in `coach_advice`.
8. Returns the advice to the web UI.

The system instruction is in `static/ai_setting.py`.

### Existing coaching logic

The prompt defines goal modes:
- FTP Increase
- Base Build
- Race Taper
- Endurance

It evaluates:
- Weekly workload delta (>20% flag).
- TSB trajectory (current TSB below -15 and period minimum below -20).
- 7-day CTL ramp rate (>2.0).
- Power time-in-zone / Z3 grey-zone creep.
- Decoupling (>10% on Z2/endurance rides).
- Activity-name fatigue signals.

Prescription rules:
- Determines `Productive` vs `Maladaptive`.
- If maladaptive, recommends recovery or very light Z1/Z2 regardless of goal.
- Allows Z4+ only when state is productive.
- Calculates absolute power targets from athlete FTP.
- Provides workout templates from recovery through sprint sessions.
- Requires a strict JSON response with `status`, `insights`, `recommendation`, and `metrics_flagged`.

## 7. Earlier partial schema snapshot

The original `schema.sql` included in the source archive defined only four tables and was incomplete relative to the application code. It is superseded by the live schema-only export documented in Section 12.

Use Section 12 as the current database-structure reference. Retain the original `schema.sql` only as an older partial snapshot; do not treat it as the definitive data dictionary.

## 8. Initial implementation observations to validate

These are code-reading observations, not confirmed production-data errors:

1. **Coach weekly comparison window:** `gather_coach_context()` labels activities within the last seven days as `this_week_tss`, but accumulates all included older activities (within the 16-day activity window) into `prev_week_tss`. This is not necessarily a clean previous-seven-day comparison.
2. **Ramp-rate indexing:** `trend_data[-1]['ctl'] - trend_data[-7]['ctl']` spans six index intervals if the trend has one row per calendar day, despite being named `ramp_rate_7d`.
3. **Trend-window comment mismatch:** the code comment says only seven daily rows are sent, but the default `history_days` is 16 and the code sends that 16-row window.
4. **Sample-rate assumption:** weighted power and interval bests use sample counts as seconds. Confirm streams are one-second samples before relying on these windows.
5. **HR fallback stress score:** HR-derived stress is stored in the same TSS field as power-derived TSS. Any aggregate analysis should identify which activities used which method.
6. **Schema mismatch:** the included schema dump is incomplete relative to the code's table/column references.

These should be checked before using the app's calculated load history as a fully validated training source.

## 9. What this means for an external cycling coach

For a separate coaching system, keep source responsibilities explicit:

- **Strava:** activity-level cycling performance and exercise metrics.
- **The Cycling Stats app:** its own calculated performance metrics, training stress, CTL/ATL/TSB, power curves, classifications and training history.
- **Garmin:** physiological and recovery information only (sleep, HRV, resting HR, readiness, stress, Body Battery and related physiological trends).

Do not replace the app's calculations with Garmin training-load metrics. Do not treat Garmin activity analytics as a second source of cycling performance when the agreed architecture assigns that role to Strava and the app.

## 10. Current coverage and remaining unknowns

The following have now been added to this map:
- `run_sync.py`, describing full and targeted Strava synchronization.
- A live PostgreSQL schema-only export, documenting the nine tables and declared database relationships.

The map is still not a substitute for source code or a live database inspection. Some details remain unknown unless separately checked, including:
- Actual rows and values in `training_zones`.
- Current production data quality, row counts and whether declared relationships are populated.
- Deployment configuration, scheduled jobs and the exact production execution environment.
- Any source files, migrations or database objects not included in the uploaded archive or schema-only export.

Request further files or database extracts only when they are relevant to a specific task. Do not ask for a full codebase upload by default.


## 11. Synchronization orchestrator: `run_sync.py`

`run_sync.py` is the top-level Strava synchronization orchestrator. It is separate from the per-activity analytics implementation.

### Full athlete synchronization: `run_sync(athlete_id)`

1. Opens a PostgreSQL connection and checks whether the athlete already exists.
2. Retrieves a valid Strava access token.
3. Refreshes the athlete profile if the athlete is new or `REFRESH_USER_PROFILE` is enabled.
4. Determines which activities to fetch:
   - If `REFRESH_HISTORY` is enabled, fetches page 1 with up to 200 activities.
   - If the athlete has no stored activity timestamp, treats them as a new user and fetches up to `NEW_USER_PAGES_TO_FETCH` pages, with 200 activities per page.
   - Otherwise performs an incremental fetch using Strava's `after` timestamp, based on the latest activity timestamp already stored for that athlete.
5. Saves the activity summaries to PostgreSQL.
6. Selects activities for detailed stream retrieval:
   - For a new user, selects activities from the last 90 days and limits them to `NEW_USER_STREAMS_LOAD_COUNT`.
   - For an existing user, selects all activities returned by the incremental fetch.
7. Sorts selected activities chronologically, retrieves streams, and calls `process_activity_metrics()` for each.
8. Invalidates analytics from the earliest selected activity date and invokes `sync_local_analytics()` to recalculate downstream analytics.

### Targeted activity synchronization: `sync_single_activity()`

1. Retrieves the athlete's token.
2. Fetches the selected activity's latest Strava detail/metadata.
3. Saves the updated activity.
4. Synchronizes its streams.
5. If `run_analytics=True`, invalidates analytics from one day before the activity's local date and triggers the analytics crawler with that activity as the priority activity.

The direct per-activity `process_activity_metrics()` call in this function is currently disabled by an `if False` block. The subsequent analytics crawler is the active recalculation path.

### Operational details

- The script can process all registered athletes, one specified athlete, or one specified activity (when both athlete ID and activity ID are supplied).
- It sleeps for one second between activity stream fetches.
- On a stream-fetch error containing `429`, it waits 30 seconds before continuing.
- Configuration controls such as `REFRESH_USER_PROFILE`, `REFRESH_HISTORY`, `ANALYTICS_RECALC_SIZE`, `NEW_USER_PAGES_TO_FETCH`, and `NEW_USER_STREAMS_LOAD_COUNT` are imported from `config.py`.

### Relationship to the analytics modules

`run_sync.py` orchestrates retrieval and scheduling. It delegates:
- Strava communication to `core.strava_api`.
- Activity-level calculations to `core.processor.process_activity_metrics()`.
- Queued/repeated analytics processing to `core.crawl_analytics.sync_local_analytics()`.

It does not itself define the TSS, CTL, ATL, TSB or power-curve formulas.

### Remaining uncertainty

The exact operational behaviour of the invoked crawler depends on `core/crawl_analytics.py` and the database functions it calls. The script alone does not establish whether every fetched activity is always successfully processed, nor does it document the current production schedule or deployment mechanism.


## 12. Live PostgreSQL schema (`schema_full.sql`)

The uploaded schema-only dump was generated from PostgreSQL 14.18. It defines nine tables, three sequences, one trigger function, one trigger, primary keys, indexes and foreign keys.

### Tables and key contents

| Table | Role | Important fields |
|---|---|---|
| `users` | Athlete identity, Strava credentials and fitness baselines | `athlete_id`, tokens, `manual_ftp`, `detected_ftp`, `manual_max_hr`, `detected_max_hr`, manual/detected LTHR, weight and detection source/timestamps |
| `activities` | Strava activity summary and metadata | `strava_id`, `athlete_id`, type, local start time, duration, distance, elevation, average/max power and HR, raw JSON, map data, recalculation flags |
| `activity_streams` | Detailed activity time series | integer/double-precision arrays for time, distance, velocity, HR, cadence, watts, temperature, movement, altitude; JSONB lat/lng |
| `activity_laps` | Activity laps, including manual/hidden laps | lap indexes, stream indexes, duration, distance, power, HR, cadence, manual/hidden flags and parent lap |
| `activity_analytics` | Per-activity calculated metrics | peak power/HR, weighted average power, FTP/HR/LTHR baselines, VI, EF, intensity score, VAM, decoupling, power/HR/cadence curves, TSS, time-in-zone JSON and classification |
| `athlete_daily_metrics` | Daily training-load time series | athlete, date, TSS, CTL, ATL, TSB |
| `training_zones` | Configurable training zones | category, zone number, min/max values, name, description, color, percentage flag and calculation basis |
| `activity_classification_meta` | Presentation metadata for activity classes | slug, display name, accent color, background color and icon class |
| `coach_advice` | Stored AI coaching outputs and reproducibility context | athlete/activity IDs, advice JSON, goal, model, system instruction, prompt and athlete-context JSON |

### Relationships declared in the database

- `users.athlete_id` → `activities.athlete_id`
- `activities.strava_id` → `activity_analytics.strava_id` (`ON DELETE CASCADE`)
- `activities.strava_id` → `activity_streams.strava_id` (`ON DELETE CASCADE`)
- `activities.strava_id` → `activity_laps.strava_id` (`ON DELETE CASCADE`)

Primary keys:
- `users`: `athlete_id`
- `activities`: `strava_id`
- `activity_analytics`: `strava_id`
- `activity_streams`: `id`, with a separate unique constraint on `strava_id`
- `activity_laps`: `lap_id`
- `athlete_daily_metrics`: composite key `(athlete_id, date)`
- `training_zones`: `id`
- `activity_classification_meta`: `slug`
- `coach_advice`: `id`

### Important schema observations

1. `athlete_daily_metrics` has no declared foreign key to `users`.
2. `coach_advice` has no declared foreign keys to `users` or `activities`, despite storing `athlete_id` and `strava_id`.
3. `training_zones` is independent of athlete and activity tables in the declared schema.
4. `activity_streams.strava_id` is unique, so the schema allows at most one stream record per activity.
5. The schema stores Strava access and refresh tokens in `users`; these are credentials and must never be included in exported data or prompts.
6. `activities.weighted_average_watts` is documented in the schema as calculated Normalized Power, while `activity_analytics.weighted_avg_power` also stores weighted average power. The code path should be treated as the authority for which field is populated and consumed.
7. `activity_analytics.training_stress_score` is a single numeric field. The schema does not distinguish power-derived TSS from the HR-derived stress estimate described in the application code.
8. The dump contains structure only, not table contents. It does not reveal the actual zone rows, athlete values, row counts, or whether every declared relationship is populated in practice.

This live schema resolves the earlier mismatch with the supplied `schema.sql`: the latter was only a partial schema snapshot, not the complete current database definition.


## 13. Working with this codebase

- Treat this document as the primary technical overview of the application.
- Do not request or inspect the entire codebase by default.
- Ask for specific source files only when they are necessary for the current task.
- Before requesting a file, check whether the information is already documented here or available in files provided in the current conversation.
- Explain briefly why each requested file is needed.
- Do not ask the user to upload files speculatively.
- When discovering important architectural changes, update this document.
- Never include credentials, tokens or secrets in this document.
- For debugging or code changes, inspect the relevant current source files rather than assuming this map contains implementation-level detail.
- Treat observations and potential issues in this document as hypotheses until verified against the relevant current code and, where necessary, actual database data.
