#!/usr/bin/env bash
set -Eeuo pipefail
PROC_ROOT=${PROC_ROOT:-/proc}
SYS_ROOT=${SYS_ROOT:-/sys}
ROOT_FS=${ROOT_FS:-/}

read_cpu() {
  local line user nice system idle iowait irq softirq steal rest total idle_all
  read -r line < "$PROC_ROOT/stat"
  read -r _ user nice system idle iowait irq softirq steal rest <<< "$line"
  total=$((user + nice + system + idle + iowait + irq + softirq + steal))
  idle_all=$((idle + iowait))
  printf '%s %s\n' "$total" "$idle_all"
}

cpu_percent() {
  local a b t1 i1 t2 i2 dt di
  read -r t1 i1 < <(read_cpu)
  sleep 1
  read -r t2 i2 < <(read_cpu)
  dt=$((t2-t1)); di=$((i2-i1))
  if (( dt <= 0 )); then printf '0.0'; else awk -v dt="$dt" -v di="$di" 'BEGIN {v=100*(dt-di)/dt; if(v<0)v=0; if(v>100)v=100; printf "%.1f",v}'; fi
}

memory_values() {
  awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {if(t>0){u=t-a; p=100*u/t; printf "%.0f %.0f %.1f\n",t/1024,u/1024,p}else{print "0 0 0.0"}}' "$PROC_ROOT/meminfo"
}

disk_values() {
  df -Pk "$ROOT_FS" | awk 'NR==2 {total=$2; used=$3; avail=$4; pct=$5; sub(/%/,"",pct); printf "%.0f %.0f %.0f %.1f\n",total/1024/1024,used/1024/1024,avail/1024/1024,pct}'
}

load_value() { awk '{print $1}' "$PROC_ROOT/loadavg"; }
network_bytes() {
  local net_file="$PROC_ROOT/net/dev"

  if [[ ! -r "$net_file" ]]; then
    net_file="/proc/net/dev"
  fi

  if [[ ! -r "$net_file" ]]; then
    printf '0 0\n'
    return
  fi

  awk -F'[: ]+' 'NR>2 {rx+=$3; tx+=$11} END {printf "%.0f %.0f\n",rx,tx}' "$net_file"
}
swap_percent() {
  awk '/^SwapTotal:/ {t=$2} /^SwapFree:/ {f=$2} END {if(t>0) printf "%.1f\n",100*(t-f)/t; else print "0.0"}' "$PROC_ROOT/meminfo"
}
temperature_value() {
  local f raw
  for f in "$SYS_ROOT"/class/thermal/thermal_zone*/temp; do
    [[ -r "$f" ]] || continue
    read -r raw < "$f" || continue
    awk -v v="$raw" 'BEGIN {if(v>1000)v/=1000; if(v>0 && v<150) printf "%.1f\n",v; else printf "\n"}'
    return
  done
  printf '\n'
}

collect_once() {
  local cpu mem_total mem_used mem_pct disk_total disk_used disk_free disk_pct load rx tx temp swap ts
  cpu=$(cpu_percent)
  read -r mem_total mem_used mem_pct < <(memory_values)
  read -r disk_total disk_used disk_free disk_pct < <(disk_values)
  load=$(load_value)
  read -r rx tx < <(network_bytes)
  temp=$(temperature_value)
  swap=$(swap_percent)
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' "$ts" "$cpu" "$mem_total" "$mem_used" "$mem_pct" "$disk_total" "$disk_used" "$disk_free" "$disk_pct" "$load" "$rx" "$tx" "${temp:-NA}" "$swap"
}
