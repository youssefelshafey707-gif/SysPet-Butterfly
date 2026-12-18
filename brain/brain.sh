#!/bin/bash

# ==========================================
# SysPet - Latifa
# Brain: System Health Prediction
# ==========================================

# 1. Project Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
HISTORY_FILE="${HISTORY_FILE:-$PROJECT_DIR/data/history.csv}"

# 2. Prediction Configuration
MAX_RECORDS=12
MIN_RECORDS=3
PREDICTION_MINUTES=30
MAX_GAP_SECONDS=60

CPU_WARNING="${CPU_WARNING:-80}"
MEMORY_WARNING="${MEMORY_WARNING:-80}"
DISK_FREE_WARNING_GB="${DISK_FREE_WARNING_GB:-5}"
SWAP_WARNING="${SWAP_WARNING:-50}"

# 3. Check History File
if [[ ! -f "$HISTORY_FILE" ]]; then
    echo '{"status":"error","reason":"History file not found"}'
    exit 1
fi

# 4. Read, Validate, and Analyze History
# All AWK variables must be passed before the opening program quote.
awk -F',' \
    -v max_records="$MAX_RECORDS" \
    -v min_records="$MIN_RECORDS" \
    -v prediction_minutes="$PREDICTION_MINUTES" \
    -v max_gap_seconds="$MAX_GAP_SECONDS" \
    -v cpu_limit="$CPU_WARNING" \
    -v memory_limit="$MEMORY_WARNING" \
    -v disk_limit="$DISK_FREE_WARNING_GB" \
    -v swap_limit="$SWAP_WARNING" '

# Skip the CSV header.
NR == 1 { next }

# Accept only rows with 14 columns and numeric values for the metrics
# used by the prediction. The temperature field may be empty in WSL2.
NF == 14 &&
$2 ~ /^[0-9]+([.][0-9]+)?$/ &&
$5 ~ /^[0-9]+([.][0-9]+)?$/ &&
$6 ~ /^[0-9]+([.][0-9]+)?$/ &&
$8 ~ /^[0-9]+([.][0-9]+)?$/ &&
$14 ~ /^[0-9]+([.][0-9]+)?$/ {

    # Parse the collector timestamp format: YYYY-MM-DD HH:MM:SS.
    if ($1 !~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}[ ][0-9]{2}:[0-9]{2}:[0-9]{2}$/)
        next

    split($1, datetime, " ")
    split(datetime[1], date_parts, "-")
    split(datetime[2], time_parts, ":")

    timestamp = mktime(date_parts[1] " " date_parts[2] " " date_parts[3] " " time_parts[1] " " time_parts[2] " " time_parts[3])
    if (timestamp < 0)
        next

    # Ignore duplicate or older timestamps.
    if (count > 0 && timestamp <= time[count])
        next

    # A gap larger than the configured interval starts a fresh window.
    # This prevents a long idle period from being treated as a continuous trend.
    if (count > 0 && timestamp - time[count] > max_gap_seconds) {
        delete time
        delete cpu
        delete memory
        delete disk_total
        delete disk_free
        delete swap
        count = 0
    }

    count++
    time[count] = timestamp
    cpu[count] = $2 + 0
    memory[count] = $5 + 0
    disk_total[count] = $6 + 0
    disk_free[count] = $8 + 0
    swap[count] = $14 + 0

    # Retain only the most recent MAX_RECORDS valid measurements.
    if (count > max_records) {
        for (i = 1; i < max_records; i++) {
            time[i] = time[i + 1]
            cpu[i] = cpu[i + 1]
            memory[i] = memory[i + 1]
            disk_total[i] = disk_total[i + 1]
            disk_free[i] = disk_free[i + 1]
            swap[i] = swap[i + 1]
        }
        delete time[max_records + 1]
        delete cpu[max_records + 1]
        delete memory[max_records + 1]
        delete disk_total[max_records + 1]
        delete disk_free[max_records + 1]
        delete swap[max_records + 1]
        count = max_records
    }
}

END {
    # 5. Require enough consecutive measurements.
    if (count < min_records) {
        printf "{\"status\":\"insufficient_data\",\"records\":%d,\"required\":%d,\"reason\":\"Not enough valid measurements within the latest continuous time window\"}\n", count, min_records
        exit
    }

    # 6. Calculate averages and elapsed-time coordinates.
    sum_cpu = sum_memory = sum_disk = sum_swap = 0
    sum_x = sum_x2 = 0

    for (i = 1; i <= count; i++) {
        x[i] = (time[i] - time[1]) / 60
        sum_x += x[i]
        sum_x2 += x[i] * x[i]
        sum_cpu += cpu[i]
        sum_memory += memory[i]
        sum_disk += disk_free[i]
        sum_swap += swap[i]
    }

    avg_cpu = sum_cpu / count
    avg_memory = sum_memory / count
    avg_disk = sum_disk / count
    avg_swap = sum_swap / count
    mean_x = sum_x / count
    denominator = sum_x2 - (sum_x * sum_x / count)

    # 7. Calculate linear-regression slopes per minute.
    numerator_cpu = numerator_memory = numerator_disk = numerator_swap = 0
    for (i = 1; i <= count; i++) {
        numerator_cpu += (x[i] - mean_x) * (cpu[i] - avg_cpu)
        numerator_memory += (x[i] - mean_x) * (memory[i] - avg_memory)
        numerator_disk += (x[i] - mean_x) * (disk_free[i] - avg_disk)
        numerator_swap += (x[i] - mean_x) * (swap[i] - avg_swap)
    }

    if (denominator > 0) {
        slope_cpu = numerator_cpu / denominator
        slope_memory = numerator_memory / denominator
        slope_disk = numerator_disk / denominator
        slope_swap = numerator_swap / denominator
    } else {
        slope_cpu = slope_memory = slope_disk = slope_swap = 0
    }

    # 8. Project each metric 30 minutes ahead.
    future_cpu = cpu[count] + slope_cpu * prediction_minutes
    future_memory = memory[count] + slope_memory * prediction_minutes
    future_disk = disk_free[count] + slope_disk * prediction_minutes
    future_swap = swap[count] + slope_swap * prediction_minutes

    # Clamp projections to physically meaningful ranges.
    if (future_cpu < 0) future_cpu = 0
    if (future_cpu > 100) future_cpu = 100
    if (future_memory < 0) future_memory = 0
    if (future_memory > 100) future_memory = 100
    if (future_swap < 0) future_swap = 0
    if (future_swap > 100) future_swap = 100
    if (future_disk < 0) future_disk = 0
    if (future_disk > disk_total[count]) future_disk = disk_total[count]

    # 9. Detect current or projected threshold risks.
    risks = ""
    risk_count = 0

    if (cpu[count] >= cpu_limit || (slope_cpu > 0 && future_cpu >= cpu_limit)) {
        risks = risks "CPU"
        risk_count++
    }
    if (memory[count] >= memory_limit || (slope_memory > 0 && future_memory >= memory_limit)) {
        if (risk_count > 0) risks = risks ", "
        risks = risks "Memory"
        risk_count++
    }
    if (disk_free[count] <= disk_limit || (slope_disk < 0 && future_disk <= disk_limit)) {
        if (risk_count > 0) risks = risks ", "
        risks = risks "Disk"
        risk_count++
    }
    if (swap[count] >= swap_limit || (slope_swap > 0 && future_swap >= swap_limit)) {
        if (risk_count > 0) risks = risks ", "
        risks = risks "Swap"
        risk_count++
    }

    if (risk_count > 0) {
        status = "warning"
        reason = "Possible threshold risk within the next 30 minutes: " risks
    } else {
        status = "normal"
        reason = "No monitored threshold is currently crossed or projected to be crossed within the next 30 minutes"
    }

    # 10. Emit structured JSON for the dashboard and other components.
    printf "{"
    printf "\"status\":\"%s\",", status
    printf "\"reason\":\"%s\",", reason
    printf "\"records_analyzed\":%d,", count
    printf "\"prediction_minutes\":%d,", prediction_minutes
    printf "\"current\":{\"cpu_pct\":%.2f,\"memory_pct\":%.2f,\"disk_free_gb\":%.2f,\"swap_pct\":%.2f},", cpu[count], memory[count], disk_free[count], swap[count]
    printf "\"average\":{\"cpu_pct\":%.2f,\"memory_pct\":%.2f,\"disk_free_gb\":%.2f,\"swap_pct\":%.2f},", avg_cpu, avg_memory, avg_disk, avg_swap
    printf "\"trend_per_minute\":{\"cpu_pct\":%.4f,\"memory_pct\":%.4f,\"disk_free_gb\":%.4f,\"swap_pct\":%.4f},", slope_cpu, slope_memory, slope_disk, slope_swap
    printf "\"estimated_after_30_min\":{\"cpu_pct\":%.2f,\"memory_pct\":%.2f,\"disk_free_gb\":%.2f,\"swap_pct\":%.2f}", future_cpu, future_memory, future_disk, future_swap
    printf "}\n"
}
' "$HISTORY_FILE"
