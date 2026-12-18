# SysPet — Latifa Design Decisions

## 1. Creature and Personality
Name: Latifa
Creature: Butterfly
Personality: A friendly system companion that reacts to system health.
The dashboard uses seven named moods and a short message for each mood.

## 2. Log Format
Format: CSV with a header.
Collection interval: 5 seconds.

Fields:
timestamp,cpu_pct,mem_total_mb,mem_used_mb,mem_pct,disk_total_gb,disk_used_gb,disk_free_gb,disk_pct,load1,net_rx_bytes,net_tx_bytes,temp_c,swap_pct

CSV was selected because it is simple to append from Bash and inspect with
Linux tools such as awk, tail, and standard spreadsheet software.

## 3. Thresholds
The current implementation uses these provisional thresholds:
- Feverish: CPU >= 85% or temperature >= 80 C.
- Hungry: free disk space < 10 GB.
- Tired: memory >= 80% or swap >= 50% (current implementation; review against assignment).
- Sleeping: CPU < 5% and memory < 20% (current implementation; it does not yet prove several minutes of inactivity).
- Scared: a security event or failed integrity check.
- Worried: missing metrics or a Brain warning/error/insufficient-data result.
- Happy: no higher-priority mood rule is triggered.

These are team implementation choices, not thresholds supplied by the assignment.
They must be calibrated against the team's measurements.

## 4. Extra Metric
Temperature is collected when available. In the current WSL2 environment,
temperature was unavailable and the CSV temperature field remained empty.

## 5. Report Style
The Web application provides an HTML report for measurements from the last
60 minutes. It uses a table containing timestamps and the collected metrics.

## 6. Architecture
- Collector: Bash script reads system metrics and appends CSV history.
- Brain: Bash and awk analyze recent history and produce a 30-minute
  trend-based prediction in JSON.
- Guard Dog: Bash security checks monitor listening endpoints, high-CPU
  processes, file integrity, and authentication log events.
- Web: Flask serves the dashboard, API, and HTML report.
- Docker Compose runs the four services.

## 7. Limitations
- Brain currently uses a trend heuristic, not a trained machine-learning model.
- Temperature is unavailable in the tested WSL2 environment.
- Mood rules and individual face artwork require final validation against
  the assignment.

## Mood Logic Update — 2026-12-18

This section supersedes the earlier mood-rule description where the rules differ.

- Scared: integrity failure, recent Guard security warning, or recent new-listener warning.
- Feverish: temperature >= 80 C, only when temperature data is available.
- Hungry: free disk space < 10 GB.
- Tired: CPU >= 80% or load average >= the available CPU count.
- Worried: missing metrics or Brain warning/error/insufficient_data.
- Sleeping: requires at least five minutes of continuous low CPU (< 5%) and low load (< 1), with recent measurements.
- Happy: fallback state when no higher-priority condition applies.

Temperature may be unavailable in the WSL2 environment. In that case, the Feverish rule cannot be evaluated from live temperature data.

Verification on 2026-12-18:
- Local mood tests: 8/8 passed (reported test result).
- Dashboard: HTTP 200.
- Report: HTTP 200.
- API: HTTP 200.
- Collector: online.
- Integrity: ok.
- Brain: normal.
- History records at verification: 781.
