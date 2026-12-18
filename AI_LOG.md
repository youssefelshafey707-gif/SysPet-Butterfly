# AI Usage Log — SysPet / Latifa

This file records AI assistance used during project development.
The team remains responsible for reviewing, understanding, testing, and validating all accepted changes.

## 2026-12-18 — Docker and Integration Work

### Assistance requested
- Help configure Dockerfiles and Docker Compose for Collector, Brain, Guard, and Web.
- Diagnose Alpine package installation failure caused by requesting the unavailable package `awk`.
- Replace the package with `gawk` and rebuild the images.
- Diagnose Guard false-positive alerts caused by Docker embedded DNS at `127.0.0.11`.
- Diagnose SHA-256 integrity mismatches after project scripts changed.
- Verify the shared data flow between Collector, Brain, and Web.

### Suggestions accepted and applied
- Use `gawk` in Alpine-based service images.
- Run the four services through Docker Compose.
- Keep service containers running as non-root UID/GID 1000.
- Use a shared data directory for history, alerts, and Brain prediction output.
- Exclude Docker's embedded DNS endpoint `127.0.0.11` from the Guard listening-endpoint comparison.
- Refresh the SHA-256 baseline after reviewing the current project scripts.
- Rebuild the Web image after updating `guard.sh`, so its copied integrity-check target matches the baseline.

### Validation performed
- All four Docker images built successfully.
- All four containers started and remained Up.
- Collector wrote metric history.
- Brain produced a JSON prediction.
- Web API returned HTTP 200 and showed Collector online.
- API integrity status returned `ok`, with all three script hashes verified.

### Limitations
- Brain prediction is a trend-based heuristic, not a trained ML model.
- WSL2 temperature data was unavailable in the tested environment.
- Failed-login monitoring and other remaining assignment requirements still need implementation and validation.


## 2026-12-18 — Mood Logic and HTML Report Assistance

- AI assistance was used to review and test the seven-mood decision logic and the HTML report implementation.
- The actual choose_mood() source was inspected before designing the test cases.
- A Python test was run inside the Web Docker container using synthetic inputs.
- Result reported by the user: 7/7 mood tests passed.
- The test checked the existing implementation; it did not modify production history or create real system-load events.
- The user should retain responsibility for understanding and validating the implementation before submission.


## 2026-12-18 — Mood Logic and Regex Debugging

- Used assistance to refine the seven mood decision rules and prepare synthetic tests.
- Kept the mood rules after reviewing the project requirements and current environment limitations.
- The first Docker API verification exposed an invalid timestamp regex in has_recent_security_alert.
- Inspected the actual source, corrected the regex, ran Python syntax and timestamp matching checks, and rebuilt the Web service.
- Final observed verification: Dashboard HTTP 200, Report HTTP 200, API HTTP 200; Collector online, Integrity ok, Brain normal.
- The local mood test result reported by the user was 8/8 passed.
