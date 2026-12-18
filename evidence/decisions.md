# SysPet — Technical Decision Log

## Collector
Options considered:
- Store metrics in a database.
- Append measurements to a CSV file.

Decision:
Use CSV with a header and a 5-second collection interval.

Reason:
CSV is easy to generate with Bash, inspect with standard Linux tools,
share between Docker services, and use as input for the Brain.

## Brain
Options considered:
- A trained machine-learning model.
- A lightweight moving trend over recent measurements.

Decision:
Use Bash and awk for a trend-based heuristic.

Reason:
It fits the course's Bash/Linux scope and works with the collected history.
Limitation: it is a heuristic, not a trained ML model.

## Web
Options considered:
- A separate frontend framework.
- HTML, CSS, JavaScript served by Flask.

Decision:
Use a lightweight Flask application with HTML, CSS, and JavaScript.

Reason:
It keeps the dashboard simple and exposes the metrics and prediction
through a small API.

## Containers
Decision:
Use Docker Compose with separate Collector, Brain, Guard, and Web services.

Reason:
The components can run independently while sharing the required data
directory.

Security choices:
- Non-root service users.
- Read-only container filesystems where configured.
- Temporary filesystems for runtime temporary data.
- Dropped Linux capabilities and no-new-privileges where configured.

## Guard Dog
Decision:
Use Bash checks for listening endpoints, high-CPU processes, file
integrity, and authentication log patterns.

Reason:
These checks use Linux tools and logs relevant to the assignment.
Docker's embedded DNS endpoint is filtered to avoid a known false positive.

## Report
Decision:
Generate an HTML report from the CSV history, filtered to the last 60 minutes.

Reason:
It directly satisfies the requested readable HTML report and uses the
same history already produced by the Collector.
