#!/usr/bin/env bash
set -Eeuo pipefail
umask 0002

HISTORY=${HISTORY_FILE:-/data/history.csv}
OUT=${PREDICTION_FILE:-/data/prediction.json}
CPU_LIMIT=${CPU_WARNING:-70}
DISK_LIMIT=${DISK_FREE_WARNING_GB:-5}
INTERVAL=${COLLECT_INTERVAL:-5}

FACTOR=$(awk -v s="$INTERVAL" 'BEGIN {if(s<1)s=5; printf "%.4f",1800/s}')

if [[ ! -s "$HISTORY" ]] || [[ $(wc -l < "$HISTORY") -lt 4 ]]; then
  printf '{"status":"insufficient_data","risk":false,"reason":"At least three measurements are required."}\n' > "$OUT"
  exit 0
fi

# Use up to the last 12 valid records. Estimate 30-minute direction from recent slope.
awk -F, -v cpu_limit="$CPU_LIMIT" -v disk_limit="$DISK_LIMIT" -v factor="$FACTOR" '
NR>1 && $2 ~ /^[0-9.]+$/ && $8 ~ /^[0-9.]+$/ {cpu[++n]=$2; disk[n]=$8}
END {
 if(n<3){print "{\"status\":\"insufficient_data\",\"risk\":false,\"reason\":\"Not enough valid measurements.\"}"; exit}
 start=n-11; if(start<1)start=1
 c0=cpu[start]; c1=cpu[n]; d0=disk[start]; d1=disk[n]
 cs=(c1-c0)/(n-start); ds=(d1-d0)/(n-start)
 cpred=c1+cs*factor
 # CPU utilization must remain within the valid 0-100% range.
 if(cpred<0) cpred=0
 if(cpred>100) cpred=100
 dpred=d1+ds*factor
 risk=(cpred>=cpu_limit || dpred<=disk_limit)
 if(cpred>=cpu_limit) reason="CPU trend projects a threshold crossing within 30 minutes if the recent trend continues."
 else if(dpred<=disk_limit) reason="Free-disk trend projects a threshold crossing within 30 minutes if the recent trend continues."
 else reason="Recent CPU and free-disk trends do not currently project a configured threshold crossing."
 printf "{\"status\":\"ok\",\"risk\":%s,\"cpu_now\":%.1f,\"cpu_projected\":%.1f,\"disk_free_now_gb\":%.1f,\"disk_free_projected_gb\":%.1f,\"reason\":\"%s\"}\n",(risk?"true":"false"),c1,cpred,d1,dpred,reason
}' "$HISTORY" > "$OUT"
