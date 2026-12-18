#!/bin/bash

# ==========================================
# SysPet - Latifa
# Collector: System Monitoring
# ==========================================


# 1. Project Configuration

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

DATA_DIR="${DATA_DIR:-$PROJECT_DIR/data}"
HISTORY_FILE="${HISTORY_FILE:-$DATA_DIR/history.csv}"
ALERTS_FILE="${ALERTS_FILE:-$DATA_DIR/alerts.log}"

COLLECT_INTERVAL="${COLLECT_INTERVAL:-5}"
HOST_PROC="${HOST_PROC:-/proc}"
HOST_ROOT="${HOST_ROOT:-/}"
HOST_NET="${HOST_NET:-/proc/net/dev}"
NETWORK_INTERFACE="${NETWORK_INTERFACE:-eth0}"


# 2. Alert Thresholds

CPU_WARNING="${CPU_WARNING:-80}"
MEMORY_WARNING="${MEMORY_WARNING:-80}"
DISK_FREE_WARNING_GB="${DISK_FREE_WARNING_GB:-5}"
SWAP_WARNING="${SWAP_WARNING:-50}"


# 3. Alert State

# These variables prevent repeating the same alert
# while the problem is still active.

ALERT_CPU_ACTIVE=0
ALERT_MEMORY_ACTIVE=0
ALERT_DISK_ACTIVE=0
ALERT_SWAP_ACTIVE=0


# 4. Initialize Data Files

initialize_files() {
    mkdir -p "$DATA_DIR"

    if [ ! -f "$HISTORY_FILE" ]; then
        echo "timestamp,cpu_pct,mem_total_mb,mem_used_mb,mem_pct,disk_total_gb,disk_used_gb,disk_free_gb,disk_pct,load1,net_rx_bytes,net_tx_bytes,temp_c,swap_pct" > "$HISTORY_FILE"
    fi

    touch "$ALERTS_FILE"
}


# 5. CPU Monitoring

get_cpu_usage() {
    local cpu user nice system idle iowait irq softirq steal
    local total1 idle1 total2 idle2

    read -r cpu user nice system idle iowait irq softirq steal _ < "$HOST_PROC/stat"

    total1=$((user + nice + system + idle + iowait + irq + softirq + steal))
    idle1=$((idle + iowait))

    sleep 1

    read -r cpu user nice system idle iowait irq softirq steal _ < "$HOST_PROC/stat"

    total2=$((user + nice + system + idle + iowait + irq + softirq + steal))
    idle2=$((idle + iowait))

    awk -v t1="$total1" -v t2="$total2" -v i1="$idle1" -v i2="$idle2" '
        BEGIN {
            total_diff = t2 - t1
            idle_diff = i2 - i1

            if (total_diff > 0)
                printf "%.2f", (total_diff - idle_diff) / total_diff * 100
            else
                print "0.00"
        }
    '
}


# 6. Memory Monitoring

get_memory_info() {
    awk '
        /^MemTotal:/ { total = $2 }
        /^MemAvailable:/ { available = $2 }
        END {
            if (total > 0) {
                used = total - available
                printf "%.2f %.2f %.2f\n", total / 1024, used / 1024, (used / total) * 100
            } else {
                print "0 0 0"
            }
        }
    ' "$HOST_PROC/meminfo"
}


# 7. Disk Monitoring

get_disk_info() {
    df -B1 "$HOST_ROOT" | awk '
        NR == 2 {
            total = $2
            used = $3
            available = $4
            percentage = (used / total) * 100
            printf "%.2f %.2f %.2f %.2f\n", total / 1073741824, used / 1073741824, available / 1073741824, percentage
        }
    '
}


# 8. Load Average

get_load_average() {
    awk '{print $1}' "$HOST_PROC/loadavg"
}


# 9. Network Monitoring

get_network_info() {
    awk -v interface="$NETWORK_INTERFACE" '
        $1 == interface ":" {
            print $2, $10
            found = 1
        }
        END {
            if (!found)
                print "0 0"
        }
    ' "$HOST_NET"
}


# 10. Swap Monitoring

get_swap_usage() {
    awk '
        /^SwapTotal:/ { total = $2 }
        /^SwapFree:/ { free = $2 }
        END {
            if (total > 0)
                printf "%.2f\n", ((total - free) / total) * 100
            else
                print "0.00"
        }
    ' "$HOST_PROC/meminfo"
}


# 11. Threshold Alerts

check_thresholds() {
    local cpu_pct="$1"
    local mem_pct="$2"
    local disk_free_gb="$3"
    local swap_pct="$4"

    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')


    # CPU Alert

    if awk -v v="$cpu_pct" -v t="$CPU_WARNING" 'BEGIN {exit !(v > t)}'; then
        if (( ALERT_CPU_ACTIVE == 0 )); then
            echo "[$timestamp] WARNING: High CPU usage: ${cpu_pct}%" | tee -a "$ALERTS_FILE"
            ALERT_CPU_ACTIVE=1
        fi
    else
        ALERT_CPU_ACTIVE=0
    fi


    # Memory Alert

    if awk -v v="$mem_pct" -v t="$MEMORY_WARNING" 'BEGIN {exit !(v > t)}'; then
        if (( ALERT_MEMORY_ACTIVE == 0 )); then
            echo "[$timestamp] WARNING: High memory usage: ${mem_pct}%" | tee -a "$ALERTS_FILE"
            ALERT_MEMORY_ACTIVE=1
        fi
    else
        ALERT_MEMORY_ACTIVE=0
    fi


    # Disk Alert

    if awk -v v="$disk_free_gb" -v t="$DISK_FREE_WARNING_GB" 'BEGIN {exit !(v < t)}'; then
        if (( ALERT_DISK_ACTIVE == 0 )); then
            echo "[$timestamp] WARNING: Low disk space: ${disk_free_gb} GiB free" | tee -a "$ALERTS_FILE"
            ALERT_DISK_ACTIVE=1
        fi
    else
        ALERT_DISK_ACTIVE=0
    fi


    # Swap Alert

    if awk -v v="$swap_pct" -v t="$SWAP_WARNING" 'BEGIN {exit !(v > t)}'; then
        if (( ALERT_SWAP_ACTIVE == 0 )); then
            echo "[$timestamp] WARNING: High swap usage: ${swap_pct}%" | tee -a "$ALERTS_FILE"
            ALERT_SWAP_ACTIVE=1
        fi
    else
        ALERT_SWAP_ACTIVE=0
    fi
}


# 12. Collect All Metrics

collect_once() {
    local timestamp cpu_pct
    local mem_total_mb mem_used_mb mem_pct
    local disk_total_gb disk_used_gb disk_free_gb disk_pct
    local load1 net_rx_bytes net_tx_bytes temp_c swap_pct

    timestamp=$(date '+%Y-%m-%d %H:%M:%S')

    cpu_pct=$(get_cpu_usage)

    read -r mem_total_mb mem_used_mb mem_pct <<< "$(get_memory_info)"

    read -r disk_total_gb disk_used_gb disk_free_gb disk_pct <<< "$(get_disk_info)"

    load1=$(get_load_average)

    read -r net_rx_bytes net_tx_bytes <<< "$(get_network_info)"

    swap_pct=$(get_swap_usage)

    # Temperature is unavailable in the current WSL2 environment.
    # Keep it empty instead of recording a fake temperature.
    temp_c=""

    # Check the collected values for threshold alerts.
    check_thresholds "$cpu_pct" "$mem_pct" "$disk_free_gb" "$swap_pct"

    # Save all metrics as one CSV row.
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
        "$timestamp" "$cpu_pct" "$mem_total_mb" "$mem_used_mb" "$mem_pct" \
        "$disk_total_gb" "$disk_used_gb" "$disk_free_gb" "$disk_pct" "$load1" \
        "$net_rx_bytes" "$net_tx_bytes" "$temp_c" "$swap_pct" >> "$HISTORY_FILE"

    echo "[$timestamp] Metrics collected successfully."
}


# 13. Main Collector Loop

main() {
    initialize_files

    echo "Latifa Collector started."
    echo "Collection interval: $COLLECT_INTERVAL seconds"

    while true; do
        local cycle_start=$SECONDS
        local elapsed

        collect_once

        elapsed=$((SECONDS - cycle_start))

        if (( elapsed < COLLECT_INTERVAL )); then
            sleep "$((COLLECT_INTERVAL - elapsed))"
        fi
    done
}


# 14. Execute Main Function

# Run main only when this script is executed directly.
# This allows us to load its functions for testing without starting the loop.

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main
fi
