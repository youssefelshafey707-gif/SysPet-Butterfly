# SysPet — Bug Stories

These stories describe issues encountered during implementation and their
actual fixes. Historical log entries are retained as debugging evidence.

## Bug 1 — Alpine package installation
Problem:
The container build failed when the image attempted to install the package
named `awk`.

What we investigated:
The requested package was not available under that name in the Alpine
repositories used by the project.

Fix:
The image configuration was changed to install `gawk`, which provides awk
functionality. The Docker images then built successfully.

Lesson:
Package names differ between Linux distributions and should be checked
against the selected base image.

## Bug 2 — Docker embedded DNS false positives
Problem:
The Guard Dog reported Docker's internal DNS endpoint at 127.0.0.11 as a
new listening endpoint.

What we investigated:
The endpoint belonged to Docker's embedded DNS networking and was not an
unexpected application listener.

Fix:
The port comparison filters out the 127.0.0.11 endpoint in both baseline
and current endpoint collection.

Lesson:
Security monitoring must distinguish expected infrastructure services
from genuinely new endpoints.

## Bug 3 — File integrity mismatch after script updates
Problem:
The Guard Dog reported a SHA-256 mismatch for guard/guard.sh after the
script had been modified.

What we investigated:
The checksum baseline and the script copy inside the Web image did not
represent the same version.

Fix:
The checksum baseline was regenerated after reviewing the current scripts,
and the Web image was rebuilt so its copied script matched the baseline.

Lesson:
Integrity baselines must be updated deliberately after authorized changes,
and dependent images must be rebuilt when they contain copied files.

## Additional observed false-positive — Authentication log
A Guard alert was generated while a grep command searched authentication
logs. The command text itself contained authentication-related keywords.
The matching logic was tightened to exclude COMMAND= records. The old
historical alert was retained; it should not be presented as a confirmed
failed login.
