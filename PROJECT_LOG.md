# SysPet - Latifa
# Project Implementation Log

## 1. Project Overview

SysPet is an Operating Systems project that monitors system resources and
security-related activity.

The system represents computer health through a friendly butterfly named Latifa.
Latifa's mood will eventually reflect the computer's resource usage and status.

The current implementation contains three components:
- Collector
- Brain
- Guard Dog

The Web Dashboard has not been implemented yet.

---

## 2. Project Structure

- README.md: Project introduction.
- PROJECT_LOG.md: Implementation and testing documentation.
- collector/collector.sh: Collects system resource measurements.
- brain/brain.sh: Analyzes historical measurements and predicts trends.
- guard/guard.sh: Performs defensive security checks.
- data/history.csv: Stores collected measurements.
- data/alerts.log: Stores Collector threshold alerts.
- data/guard_alerts.log: Stores Guard Dog security alerts.
- data/guard_files.sha256: File integrity reference hashes.
- data/guard_ports.baseline: Initial listening-port reference.
- web/: Reserved for the dashboard.
- config/: Reserved for project configuration.

---

## 3. Collector Implementation

### Purpose

The Collector gathers system measurements and saves them in a CSV history file.

### Monitored metrics

- CPU usage percentage.
- Total and used memory.
- Memory usage percentage.
- Total, used, and free disk space.
- Disk usage percentage.
- System load average.
- Network received and transmitted byte counters.
- Temperature field.
- Swap usage percentage.

### Implementation decisions

- Bash was selected to interact directly with Linux system information.
- /proc/stat is used to calculate CPU usage from two readings.
- free is used to obtain memory information.
- df is used to obtain disk information.
- /proc/loadavg provides the system load average.
- /proc/net/dev provides network byte counters.
- free provides swap information.
- AWK is used for calculations and formatting.
- Measurements are appended to history.csv.
- The collection interval is five seconds.
- Alerts are written to alerts.log when configured thresholds are crossed.

### Important environment limitations

- The temperature field is currently blank because WSL2 does not expose
  the required thermal zones in this environment.
- The network interface is currently hardcoded as eth0.
- Network values are cumulative byte counters, not network transfer rates.
- Disk values are calculated using 1024^3 bytes, so they represent GiB,
  although the CSV column names use the suffix _gb.

---

## 4. Brain Implementation

### Purpose

The Brain analyzes historical measurements and estimates future resource usage.

### Current implementation

- Bash is used to manage input and output.
- AWK performs the numerical analysis.
- The Brain reads history.csv.
- It validates the CSV records.
- It analyzes up to the last 12 valid records.
- At least three valid records are required.
- It calculates averages and linear regression trends.
- It estimates monitored values 30 minutes into the future.
- It produces structured JSON output.

### Predicted metrics

- CPU usage.
- Memory usage.
- Free disk space.
- Swap usage.

### Why linear regression?

A trend-based approach was selected as a lightweight method for analyzing
a small history of system measurements.

It estimates the direction and rate of change without requiring a
separate machine-learning training pipeline.

This is a heuristic prediction, not a trained machine-learning model.

### Current limitations

- Large time gaps between readings may affect trend accuracy.
- Prediction accuracy has not been established through long-term experiments.
- Temperature and load average are not currently included in the prediction.

---

## 5. Guard Dog Implementation

### Purpose

The Guard Dog performs defensive checks to detect selected changes
and unusual activity on the monitored system.

### Security checks

1. New listening endpoints:
   - Uses ss to list listening TCP and UDP endpoints.
   - Saves the initial state in guard_ports.baseline.
   - Compares later results with the initial baseline.
   - Reports newly detected endpoints.

2. High CPU processes:
   - Uses ps to inspect process IDs, CPU percentages, and command names.
   - Uses an 80% warning threshold.
   - Reports processes exceeding the threshold.

3. File integrity:
   - Uses sha256sum to calculate file hashes.
   - Saves reference hashes for important project scripts.
   - Uses sha256sum -c to detect modifications.

### Implementation decisions

- The Guard Dog must not run as root.
- Required commands are checked before monitoring begins.
- Bash associative arrays track active alerts to reduce repeated warnings.
- Security alerts are saved in guard_alerts.log.
- The monitoring interval is ten seconds.

### Security limitations

- A newly detected listening endpoint is not necessarily malicious.
- ps %CPU is not an instantaneous CPU measurement.
- Baseline files are stored inside the project data directory and are
  not protected against an attacker who can modify that directory.
- Legitimate script changes require an intentional baseline update.
- These checks are educational defensive monitoring features,
  not a complete security solution.

---

## 6. Guard Dog Experiments

### Experiment 1: File Integrity

Procedure:
- Created a temporary backup of guard.sh.
- Added a temporary comment to the script.
- Ran the Guard Dog.
- Checked the security alert log.
- Restored the original script.

Observed result:
- The Guard Dog detected a SHA-256 mismatch.
- It reported a file integrity warning.

An initial restoration attempt did not remove the temporary comment.
The remaining line was identified and removed.
The original baseline was then checked again.

Final verification:
- collector/collector.sh: OK
- brain/brain.sh: OK
- guard/guard.sh: OK

Result: PASS.

### Experiment 2: New Listening Port

Procedure:
- Checked that port 8765 was not listening.
- Started a temporary Python HTTP server on 127.0.0.1:8765.
- Ran the Guard Dog.

Observed result:
- The Guard Dog reported:
  New listening endpoint detected: tcp 127.0.0.1:8765

The temporary server was subsequently stopped.

Result: PASS.

### Experiment 3: High CPU Process

Procedure:
- Checked the initial process CPU usage.
- Started yes > /dev/null as a temporary background process.
- Saved its process ID.
- Ran the Guard Dog.
- Stopped the test process using kill.

Observed result:
- The Guard Dog reported:
  High CPU process detected: PID=4388, CPU=99.8%, Command=yes

The process was confirmed stopped using ps -p.

Result: PASS.

---

## 7. Guard Dog Final Validation — 17 December 2026

The Guard Dog V1 implementation was finalized and tested without running as root.
Its three active checks are new listening endpoints, high-CPU processes, and
file-integrity changes (including missing files).

Observed experiments:

1. New listening endpoint: a temporary Python HTTP server bound to
   `127.0.0.1:8765` was detected as `tcp 127.0.0.1:8765`. The test server
   was stopped after the test.
2. High CPU: a temporary `yes > /dev/null` process was detected above the
   configured 80% threshold. The test process was stopped after the test.
3. File modification: adding a temporary comment to `collector/collector.sh`
   caused a SHA-256 integrity warning. The original file was restored.
4. File deletion: temporarily removing `collector/collector.sh` also caused
   an integrity warning. The file was restored after the test.
5. Alert deduplication: repeated checks during one run did not repeatedly
   emit the same active file warning.
6. Final baseline refresh: `sha256sum -c data/guard_files.sha256` returned
   `OK` for `collector/collector.sh`, `brain/brain.sh`, and `guard/guard.sh`.

Result: PASS for the tested scenarios. The baseline was refreshed only after
restoring the temporary test changes.

## 8. Brain Runtime Fix and Validation — 17 December 2026

The uploaded project copy revealed that `-v max_gap_seconds=...` had been
placed inside the AWK program text instead of in the AWK command arguments.
This caused an AWK syntax error at runtime even though `bash -n` accepted the
Bash script. The variable is now passed with the other `-v` options, before
the opening AWK program quote.

The gap-handling logic was retained: a time gap greater than 60 seconds starts
a new continuous analysis window. This prevents the regression from treating
widely separated samples as if they were part of one uninterrupted trend.
Only valid, increasing timestamps and rows with the expected 14 CSV columns
and numeric prediction fields are analyzed. The Brain keeps up to 12 records
and requires at least 3 records in the latest continuous window.

Validation performed on the corrected script:

- `bash -n brain/brain.sh`: PASS.
- Actual `data/history.csv`: produced valid JSON; status `normal`; analyzed
  the latest 4 consecutive records; prediction horizon 30 minutes.
- Synthetic rising-trend history: produced valid JSON; status `warning`;
  correctly identified projected CPU, memory, and disk threshold risks.
- Synthetic history with a gap greater than 60 seconds: returned
  `insufficient_data` with 1 record in the latest window.
- Synthetic history with only 2 records: returned `insufficient_data`;
  minimum required is 3.
- All four JSON outputs were accepted by `python3 -m json.tool`.

The regression model remains a lightweight heuristic based on linear
regression over the available recent samples. Synthetic tests verify its
calculation and threshold behavior; they do not establish real-world
long-term prediction accuracy.

## 8. Current Development Status

Implemented:
- Collector V1.
- Brain V1 (runtime fix and focused validation completed 17 Dec 2026).
- Guard Dog V1.
- CSV history generation.
- Collector threshold alerts.
- Brain JSON predictions.
- Guard Dog security alerts.
- Initial security baselines.
- Basic component validation and experiments.

Not implemented yet:
- Web dashboard.
- Latifa's seven mood designs.
- Live dashboard integration.
- Docker Compose integration for the new project.
- Full end-to-end testing of all components together.
- Final HTML report.

---

## 9. Development Principles

- Preserve actual test results.
- Do not invent experiments or screenshots.
- Explain code and commands before relying on them.
- Record important implementation decisions.
- Keep known limitations visible.
- Test components before integrating them.
- Record AI assistance and explain any adopted code.


## Docker Build and Runtime Integration — 2026-12-18

### Implemented
- Added Dockerfiles for Collector, Brain, Guard, and Web.
- Added Docker Compose configuration with four services.
- Configured non-root execution (UID/GID 1000).
- Configured read-only containers, temporary filesystems, dropped capabilities, and no-new-privileges.
- Collector writes shared metric history every 5 seconds.
- Brain runs separately and writes prediction.json.
- Web serves the dashboard and reads shared metrics and prediction data.
- Guard monitors listening endpoints, high-CPU processes, and SHA-256 file integrity.
- Excluded Docker embedded DNS endpoint 127.0.0.11 from Guard port alerts.

### Verified Results
- `docker compose build --no-cache`: succeeded for all four images.
- `docker compose up -d`: all four containers started.
- `docker compose ps`: all four services reported Up.
- Collector generated CSV records with the expected 14-column header.
- History file reached 167 measurement records (API count).
- Brain generated a JSON prediction with status `normal`.
- Web dashboard/API returned HTTP 200.
- API integrity status returned `ok`.
- SHA-256 verification returned OK for collector.sh, brain.sh, and guard.sh.
- Guard ran without new Docker DNS or file-integrity warnings after the fixes.

### Known Limitations / Remaining Work
- Temperature is unavailable in the current WSL2 environment; temp_c is empty.
- Brain currently uses trend-based heuristic prediction, not a trained machine-learning model.
- Guard currently checks listening endpoints, high-CPU processes, and file integrity. Failed-login monitoring remains to be implemented and tested.
- Historical alerts remain in guard_alerts.log; they are retained as test history and are not evidence of current failures.

### Important Commands Used
- `docker compose build --no-cache`
- `docker compose up -d`
- `docker compose up -d --build --force-recreate guard`
- `docker compose up -d --build --force-recreate web`
- `docker compose ps`
- `docker compose logs --tail=30`
- `docker compose exec guard ss -H -lntu`
- `sha256sum collector/collector.sh brain/brain.sh guard/guard.sh`
- `sha256sum -c data/guard_files.sha256`
- `curl -s http://localhost:5000/api/status`


## 2026-12-18 — Seven Moods and HTML Report Verification

### Implementation
- Updated the Web application's choose_mood() function to support the seven required moods:
  Happy, Tired, Hungry, Feverish, Scared, Worried, Sleeping.
- Added the /report route to display measurements collected during the last 60 minutes.
- Added the HTML report template at web/templates/report.html.
- Added a dashboard link to open the report.

### Design decisions
- Mood thresholds currently used:
  - CPU >= 85% or temperature >= 80°C: Feverish.
  - Free disk space < 10 GB: Hungry.
  - Memory >= 80% or swap >= 50%: Tired.
  - CPU < 5% and memory < 20%: Sleeping.
  - Failed integrity status or recent listener alert: Scared.
  - Missing measurements or Brain warning/error/insufficient_data: Worried.
  - Otherwise: Happy.
- These thresholds are implementation decisions, not values specified by the assignment.
- Mood conditions are evaluated in their actual code order; earlier conditions take priority.

### Verification performed
- Python syntax check: passed.
- Docker Web image rebuild: completed successfully.
- All four containers were running after the rebuild.
- Dashboard endpoint returned HTTP 200.
- HTML report endpoint returned HTTP 200.
- Report page contained its title and measurement-period text.
- API reported Collector online, Integrity OK, and 313 history records at the time of the check.
- Live API mood at that time: Sleeping.
- Seven-mood logic test executed inside the Web container using synthetic in-memory inputs: 7/7 passed.

### Test limitation
The seven-mood test verifies the decision logic using synthetic inputs. It does not prove that all seven moods have been triggered by real system load experiments.

### Environment limitation
Temperature may be unavailable in the WSL2 environment. The Feverish mood can still be triggered by the CPU threshold.


### Disk stress repeat verification — 2026-12-18

- Repeated the corrected disk experiment using a 256 MB file under the project data directory on /dev/sdd.
- Collector recorded disk_used_gb increasing from 1.74 GB to 1.99 GB.
- Collector recorded disk_free_gb decreasing from 953.90 GB to 953.65 GB.
- The temporary file was removed and disk usage returned to its previous value.
- A subsequent safety check confirmed the temporary file was absent.
- All four Docker services remained running.
- Latest history.csv records continued to update.
- This was a repeat verification of the successful disk experiment, not a separate required experiment.


## 2026-12-18 — Mood Logic and Final Web Verification

- Updated the mood decision logic:
  - Scared: failed integrity check or recent Guard security/listener warning.
  - Feverish: temperature >= 80 C when temperature data is available.
  - Hungry: free disk space < 10 GB.
  - Tired: CPU >= 80% or load average >= available CPU count.
  - Worried: missing metrics or Brain warning/error/insufficient_data.
  - Sleeping: at least five minutes of continuous low CPU and low load, with recent measurements.
  - Happy: no higher-priority condition applies.
- Local mood tests: 8/8 passed.
- Docker Web rebuild completed successfully.
- Dashboard returned HTTP 200.
- HTML report returned HTTP 200.
- API returned HTTP 200.
- API verification: mood Happy, Collector online, Integrity ok, Brain normal, 781 history records.
- All four Compose services were running.
- Fixed an invalid timestamp regular expression in has_recent_security_alert.
- The first API request after the mood update returned HTTP 500 due to the invalid regex. After correcting it, the API returned HTTP 200.
- Flask still reports its development-server warning. This is not a runtime failure, but production deployment would require a production WSGI server.
