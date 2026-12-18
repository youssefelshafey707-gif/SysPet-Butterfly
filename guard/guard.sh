#!/bin/bash

# ==========================================
# SysPet - Latifa
# Guard Dog: Defensive Security Monitoring
# ==========================================

# 1. Project Configuration

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

DATA_DIR="$PROJECT_DIR/data"
ALERTS_FILE="$DATA_DIR/guard_alerts.log"
AUTH_LOG="${AUTH_LOG:-/host-auth.log}"
AUTH_SEEN="$DATA_DIR/guard_failed_auth_seen"

PORTS_BASELINE="$DATA_DIR/guard_ports.baseline"
FILES_BASELINE="$DATA_DIR/guard_files.sha256"

CHECK_INTERVAL=10
CPU_WARNING=80


# 2. Check Permissions

if [[ "$EUID" -eq 0 ]]; then
    echo "ERROR: Guard Dog must not run as root."
    exit 1
fi


# 3. Check Required Commands

for command in ss ps sha256sum awk sort comm mktemp grep; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "ERROR: Required command not found: $command"
        exit 1
    fi
done


# 4. Alert State

declare -A ACTIVE_PORT_ALERTS
declare -A ACTIVE_PROCESS_ALERTS
declare -A ACTIVE_FILE_ALERTS


# 5. Create an Alert

send_alert() {
    local message="$1"
    local timestamp

    timestamp=$(date '+%Y-%m-%d %H:%M:%S')

    echo "[$timestamp] SECURITY WARNING: $message" |
        tee -a "$ALERTS_FILE"
}


# 6. Initialize Baselines

initialize_baselines() {

    mkdir -p "$DATA_DIR" || return 1
    touch "$ALERTS_FILE" || return 1

    # Record existing authentication failures without alerting on old events.
    if [[ ! -f "$AUTH_SEEN" ]]; then
        touch "$AUTH_SEEN" || return 1

        if [[ -r "$AUTH_LOG" ]]; then
            while IFS= read -r event; do
                printf '%s' "$event" | sha256sum | awk '{print $1}' >> "$AUTH_SEEN"
            done < <(grep -aEi 'authentication failure|failed password|FAILED LOGIN|authentication error|user unknown' "$AUTH_LOG" | grep -av 'COMMAND=' || true)
        fi
    fi

    # Create the initial listening-port baseline.
    if [[ ! -f "$PORTS_BASELINE" ]]; then

        local ports_output

        if ! ports_output=$(ss -H -lntu); then
            echo "ERROR: Could not create port baseline." >&2
            return 1
        fi

        if ! printf '%s\n' "$ports_output" |
            awk 'NF >= 5 && index($5, "127.0.0.11:") != 1 {print $1 " " $5}' |
            sort -u > "$PORTS_BASELINE"; then

            echo "ERROR: Could not save port baseline." >&2
            return 1
        fi

        echo "Initial listening-port baseline created."
    fi

    # Create the initial file-integrity baseline.
    if [[ ! -f "$FILES_BASELINE" ]]; then

        local temporary_baseline
        temporary_baseline=$(mktemp) || return 1

        for file in collector/collector.sh brain/brain.sh guard/guard.sh; do

            if [[ ! -f "$PROJECT_DIR/$file" ]]; then
                echo "ERROR: Required project file missing: $file" >&2
                rm -f "$temporary_baseline"
                return 1
            fi

            if ! (
                cd "$PROJECT_DIR" &&
                sha256sum "$file"
            ) >> "$temporary_baseline"; then

                echo "ERROR: Could not hash $file" >&2
                rm -f "$temporary_baseline"
                return 1
            fi
        done

        if ! mv "$temporary_baseline" "$FILES_BASELINE"; then
            echo "ERROR: Could not save file baseline." >&2
            rm -f "$temporary_baseline"
            return 1
        fi

        echo "Initial file-integrity baseline created."
    fi
}


# 7. Check for New Listening Ports

check_new_ports() {

    local current_ports
    local ss_output
    local new_ports
    local port

    local -A CURRENT_PORT_ALERTS=()

    if [[ ! -f "$PORTS_BASELINE" ]]; then
        echo "ERROR: Port baseline not found." >&2
        return 1
    fi

    current_ports=$(mktemp) || {
        echo "ERROR: Could not create temporary file." >&2
        return 1
    }

    if ! ss_output=$(ss -H -lntu); then
        echo "ERROR: Could not read listening endpoints." >&2
        rm -f "$current_ports"
        return 1
    fi

    if ! printf '%s\n' "$ss_output" |
        awk 'NF >= 5 && index($5, "127.0.0.11:") != 1 {print $1 " " $5}' |
        sort -u > "$current_ports"; then

        echo "ERROR: Could not process listening endpoints." >&2
        rm -f "$current_ports"
        return 1
    fi

    if ! new_ports=$(comm -13 "$PORTS_BASELINE" "$current_ports"); then
        echo "ERROR: Could not compare port data." >&2
        rm -f "$current_ports"
        return 1
    fi

    while IFS= read -r port; do

        [[ -z "$port" ]] && continue

        if [[ -z "${ACTIVE_PORT_ALERTS[$port]+exists}" ]]; then
            send_alert "New listening endpoint detected: $port"
        fi

        CURRENT_PORT_ALERTS["$port"]=1

    done <<< "$new_ports"

    ACTIVE_PORT_ALERTS=()

    for port in "${!CURRENT_PORT_ALERTS[@]}"; do
        ACTIVE_PORT_ALERTS["$port"]=1
    done

    rm -f "$current_ports"
}


# 8. Check High CPU Processes

check_high_cpu_processes() {

    local ps_output
    local pid cpu command

    local -A CURRENT_PROCESS_ALERTS=()

    if ! ps_output=$(ps -eo pid=,pcpu=,comm=); then
        echo "ERROR: Could not read process information." >&2
        return 1
    fi

    while read -r pid cpu command; do

        [[ -z "$pid" ]] && continue

        if ! [[ "$cpu" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
            continue
        fi

        if awk -v value="$cpu" -v limit="$CPU_WARNING" \
            'BEGIN {exit !(value > limit)}'; then

            if [[ -z "${ACTIVE_PROCESS_ALERTS[$pid]+exists}" ]]; then
                send_alert "High CPU process detected: PID=$pid, CPU=${cpu}%, Command=$command"
            fi

            CURRENT_PROCESS_ALERTS["$pid"]=1
        fi

    done <<< "$ps_output"

    ACTIVE_PROCESS_ALERTS=()

    for pid in "${!CURRENT_PROCESS_ALERTS[@]}"; do
        ACTIVE_PROCESS_ALERTS["$pid"]=1
    done
}


# 9. Check Failed Authentication Attempts

check_failed_logins() {

    local event
    local fingerprint

    if [[ ! -r "$AUTH_LOG" ]]; then
        echo "WARNING: Authentication log is not readable: $AUTH_LOG" >&2
        return 1
    fi

    while IFS= read -r event; do

        fingerprint=$(printf '%s' "$event" | sha256sum | awk '{print $1}')

        if ! grep -Fqx "$fingerprint" "$AUTH_SEEN"; then
            printf '%s\n' "$fingerprint" >> "$AUTH_SEEN"
            send_alert "Failed authentication event detected: $event"
        fi

    done < <(
        grep -aEi 'authentication failure|failed password|FAILED LOGIN|authentication error|user unknown' "$AUTH_LOG" | grep -av 'COMMAND=' || true
    )
}


# 10. Check File Integrity

check_file_integrity() {

    local sha_output
    local result
    local file

    local -A CURRENT_FILE_ALERTS=()

    if [[ ! -f "$FILES_BASELINE" ]]; then
        echo "ERROR: File integrity baseline not found." >&2
        return 1
    fi

    if ! sha_output=$(
        cd "$PROJECT_DIR" &&
        sha256sum -c "$FILES_BASELINE" 2>&1
    ); then
        # A checksum mismatch is expected to return status 1.
        # We still inspect its output for failed files.
        :
    fi

    while IFS= read -r result; do

        case "$result" in

            *": FAILED"*)

                file="${result%%: FAILED*}"

                if [[ -z "${ACTIVE_FILE_ALERTS[$file]+exists}" ]]; then
                    send_alert "File integrity check failed: $file"
                fi

                CURRENT_FILE_ALERTS["$file"]=1
                ;;

        esac

    done <<< "$sha_output"

    ACTIVE_FILE_ALERTS=()

    for file in "${!CURRENT_FILE_ALERTS[@]}"; do
        ACTIVE_FILE_ALERTS["$file"]=1
    done
}


# 11. Main Monitoring Loop

main() {

    if ! initialize_baselines; then
        echo "ERROR: Could not initialize Guard Dog." >&2
        exit 1
    fi

    echo "Latifa Guard Dog started."
    echo "CPU warning threshold: ${CPU_WARNING}%"
    echo "Check interval: ${CHECK_INTERVAL} seconds"

    while true; do

        echo "Checking system security..."

        check_new_ports
        check_high_cpu_processes
        check_failed_logins
        check_file_integrity

        sleep "$CHECK_INTERVAL"
    done
}


# 12. Execute Main Function

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main
fi
