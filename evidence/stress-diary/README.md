# Stress Diary

The following experiments were run on the WSL2 Ubuntu environment on
2026-12-18. Times are UTC. The terminal output and matching CSV rows were
recorded in the project development conversation.

## CPU experiment
- Start: 2026-12-18 19:26:47 UTC
- End: 2026-12-18 19:27:02 UTC
- Duration: 15 seconds
- Command: `yes > /dev/null &` followed by `kill` after 15 seconds.
- Observed CPU history: 0.65% before the experiment, then 5.47%,
  5.13%, and 5.37% during the experiment.
- Collector remained running.

## Memory experiment
- Start: 2026-12-18 19:27:38 UTC
- End: 2026-12-18 19:27:55 UTC
- Duration: 17 seconds
- Command: Python allocated and touched 256 MB, then held it for 15 seconds.
- Observed memory: approximately 14.47% before, rising to 17.82% and 17.84%.
- Test exit code: 0.
- Collector remained running.

## Disk experiment
- Start: 2026-12-18 19:29:35 UTC (repeat verification)
- A 256 MB file was created under the project's data directory and removed
  after the measurements.
- Observed disk_used_gb increased from 1.74 GB to 1.99 GB.
- Observed disk_free_gb decreased from 953.90 GB to 953.65 GB.
- After cleanup, disk usage returned to its previous value.
- A subsequent check confirmed the temporary file was absent.
- All four Docker services remained running.

Important:
These are one set of experiments on one WSL2 environment. They do not
represent separate experiments for every team member. Screenshots must
be added separately if required by the submission.

## Team Members

- [Youssef Elshafey](member-youssef-elshafey.md)
- [Youssef Kamal](member-youssef-kamal.md)
- [Maram Awad](member-maram-awad.md)

Each member's experiments are recorded separately. Original timestamps,
screenshots, and matching history.csv evidence are pending collection.
