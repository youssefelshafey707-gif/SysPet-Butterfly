
#!/usr/bin/env bash
set -Eeuo pipefail
umask 0002

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/metrics.sh"

INTERVAL=${COLLECT_INTERVAL:-5}
OUT=${HISTORY_FILE:-/data/history.csv}
mkdir -p "$(dirname "$OUT")"

ALERTS=${ALERTS_FILE:-/data/alerts.log}
STATE=${ALERT_STATE_FILE:-/data/alert-state}
mkdir -p "$(dirname "$ALERTS")"
touch "$ALERTS"

if [[ ! -s "$OUT" ]]; then
  printf 'timestamp,cpu_pct,mem_total_mb,mem_used_mb,mem_pct,disk_total_gb,disk_used_gb,disk_free_gb,disk_pct,load1,net_rx_bytes,net_tx_bytes,temp_c,swap_pct\n' > "$OUT"
fi

emit_threshold_alerts() {
  local ts cpu mem diskfree temp swap old
  IFS=, read -r ts cpu _ _ mem _ _ diskfree _ _ _ _ temp swap <<< "$1"

  check_threshold() {
    local key="$1" value="$2" limit="$3" direction="$4" label="$5" active=0

    if [[ "$value" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
      if [[ "$direction" == high ]]; then
        awk -v v="$value" -v l="$limit" 'BEGIN{exit !(v>l)}' && active=1 || true
      else
        awk -v v="$value" -v l="$limit" 'BEGIN{exit !(v<l)}' && active=1 || true
      fi
    fi

    old=$(grep -E "^${key}=" "$STATE" 2>/dev/null | tail -n1 | cut -d= -f2 || true)

    if (( active )) && [[ "$old" != 1 ]]; then
      printf '%s | WARNING | %s | %s crossed threshold (%s; limit %s)\n' "$ts" "$key" "$label" "$value" "$limit" >> "$ALERTS"
    fi

    if [[ "$old" == 1 ]] && (( ! active )); then
      printf '%s | RECOVERY | %s | %s returned within threshold\n' "$ts" "$key" "$label" >> "$ALERTS"
    fi

    grep -v -E "^${key}=" "$STATE" > "$STATE.tmp" 2>/dev/null || true
    printf '%s=%s\n' "$key" "$active" >> "$STATE.tmp"
    mv "$STATE.tmp" "$STATE"
  }

  check_threshold cpu "$cpu" "${CPU_WARNING:-70}" high 'CPU usage'
  check_threshold memory "$mem" "${MEMORY_WARNING:-85}" high 'Memory usage'
  check_threshold disk "$diskfree" "${DISK_FREE_WARNING_GB:-5}" low 'Free disk space in GB'

  if [[ "$temp" != NA ]]; then
    check_threshold temperature "$temp" "${TEMP_WARNING_C:-80}" high 'CPU temperature'
  else
    check_threshold swap "$swap" "${SWAP_WARNING:-50}" high 'VM extra metric: swap utilization'
  fi
}

while true; do
  row=$(collect_once) || {
    echo "$(date -u +%FT%TZ) collector_error=measurement_failed" >&2
    sleep "$INTERVAL"
    continue
  }

  { flock -x 9; printf '%s\n' "$row" >&9; } 9>>"$OUT"

  emit_threshold_alerts "$row"

  sleep_for=$(awk -v interval="$INTERVAL" 'BEGIN {v=interval-1; if(v<0)v=0; printf "%.2f",v}')
  sleep "$sleep_for"
done
