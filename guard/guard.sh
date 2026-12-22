#!/usr/bin/env bash
set -Eeuo pipefail
umask 0002

ALERTS=${ALERTS_FILE:-/data/alerts.log}
INTERVAL=${GUARD_INTERVAL:-15}
CPU_LIMIT=${PROCESS_CPU_WARNING:-80}
TRUSTED_LISTENERS=${TRUSTED_LISTENERS:-0.0.0.0:8080}

mkdir -p "$(dirname "$ALERTS")"
touch "$ALERTS"

PORT_BASELINE=/tmp/known-listening-ports

if command -v ss >/dev/null 2>&1; then
  ss -H -lntu | awk '{print $5}' | sort -u > "$PORT_BASELINE" || true
else
  : > "$PORT_BASELINE"
fi

log_event() {
  local key="$1" message="$2"
  local now
  now=$(date -u +%FT%TZ)

  if ! grep -Fq "$key" "$ALERTS" 2>/dev/null; then
    {
      flock -x 9
      printf '%s | SECURITY | %s | %s\n' "$now" "$key" "$message" >&9
    } 9>>"$ALERTS"
  fi
}

while true; do
  # Check 1: unusually high-CPU processes visible in this container's process namespace.
  if command -v ps >/dev/null 2>&1; then
    while read -r pid pct comm; do
      [[ "$pid" =~ ^[0-9]+$ ]] || continue
      awk -v p="$pct" -v lim="$CPU_LIMIT" 'BEGIN{exit !(p+0>lim+0)}' &&
        log_event "highcpu:$pid" "Process $comm (PID $pid) exceeded ${CPU_LIMIT}% CPU in the guard namespace."
    done < <(ps -eo pid=,pcpu=,comm= --sort=-pcpu | head -n 6)
  fi

  # Check 2: newly listening TCP/UDP ports in the guard network namespace.
  if command -v ss >/dev/null 2>&1; then
    ss -H -lntu 2>/dev/null | awk '{print $5}' | sort -u > "$PORT_BASELINE.current" || true

    while IFS= read -r endpoint; do
      [[ -n "$endpoint" ]] || continue

      case ",$TRUSTED_LISTENERS," in
        *",$endpoint,"*) continue ;;
      esac

      log_event "new-listener:$endpoint" "A listening endpoint appeared after guard startup: $endpoint."
    done < <(comm -13 "$PORT_BASELINE" "$PORT_BASELINE.current")

    cp "$PORT_BASELINE.current" "$PORT_BASELINE"
  fi

  # Check 3: failed-login patterns, only when an authentication log is mounted and readable.
  for f in /host-logs/auth.log /host-logs/secure; do
    if [[ -r "$f" ]]; then
      count=$(grep -Eic 'failed password|authentication failure|invalid user' "$f" || true)
      if (( count > 0 )); then
        log_event "failed-login-count:$count" "Authentication log currently contains $count failed-login records; inspect the source log."
      fi
      break
    fi
  done

  sleep "$INTERVAL"
done
