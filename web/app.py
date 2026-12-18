from pathlib import Path
from datetime import datetime
from collections import deque
import csv
import json
import re
import os
import subprocess

from flask import Flask, jsonify, render_template

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"

HISTORY_FILE = DATA_DIR / "history.csv"
COLLECTOR_ALERTS = DATA_DIR / "alerts.log"
GUARD_ALERTS = DATA_DIR / "guard_alerts.log"
BRAIN_SCRIPT = BASE_DIR / "brain" / "brain.sh"
BASELINE_FILE = DATA_DIR / "guard_files.sha256"

app = Flask(__name__)


def read_history():
    """Read collected system measurements from the CSV history file."""
    if not HISTORY_FILE.exists():
        return []

    try:
        with HISTORY_FILE.open("r", newline="") as file:
            return list(csv.DictReader(file))
    except (OSError, csv.Error):
        return []


def read_last_lines(path, limit=20):
    """Read only the most recent lines from a log file."""
    if not path.exists():
        return []

    try:
        with path.open("r", errors="replace") as file:
            return list(deque(file, maxlen=limit))
    except OSError:
        return []


def get_brain_prediction():
    """Read the latest prediction produced by the Brain service."""
    prediction_file = DATA_DIR / "prediction.json"

    if not prediction_file.exists():
        return {"status": "insufficient_data", "reason": "Brain prediction is not available yet"}

    try:
        with prediction_file.open("r") as file:
            return json.load(file)
    except (OSError, json.JSONDecodeError) as error:
        return {"status": "error", "reason": str(error)}


def check_integrity():
    """Check whether the monitored scripts match their SHA-256 baseline."""
    if not BASELINE_FILE.exists():
        return {"status": "missing_baseline", "details": []}

    try:
        result = subprocess.run(
            ["sha256sum", "-c", str(BASELINE_FILE)],
            cwd=BASE_DIR,
            capture_output=True,
            text=True,
            timeout=5,
            check=False
        )

        details = (result.stdout + result.stderr).strip().splitlines()

        return {
            "status": "ok" if result.returncode == 0 else "failed",
            "details": details
        }

    except (subprocess.TimeoutExpired, OSError) as error:
        return {"status": "error", "details": [str(error)]}


def get_latest_metrics(rows):
    """Convert the newest CSV row into numeric metric values."""
    if not rows:
        return None

    latest = rows[-1]
    numeric_fields = [
        "cpu_pct", "mem_total_mb", "mem_used_mb", "mem_pct",
        "disk_total_gb", "disk_used_gb", "disk_free_gb",
        "disk_pct", "load1", "net_rx_bytes", "net_tx_bytes",
        "temp_c", "swap_pct"
    ]

    metrics = {"timestamp": latest.get("timestamp")}

    for field in numeric_fields:
        value = latest.get(field, "")
        try:
            metrics[field] = float(value) if value.strip() else None
        except (ValueError, AttributeError):
            metrics[field] = None

    return metrics


def collector_status(metrics):
    """Determine whether the latest collected measurement is fresh."""
    if not metrics or not metrics.get("timestamp"):
        return "no_data"

    try:
        sample_time = datetime.strptime(
            metrics["timestamp"], "%Y-%m-%d %H:%M:%S"
        )
        age = (datetime.now() - sample_time).total_seconds()

        if age < 0:
            return "unknown"

        return "online" if age <= 15 else "stale"

    except ValueError:
        return "unknown"


def has_recent_listener_alert(lines, seconds=60):
    """Detect a new-listener alert only if its timestamp is recent."""
    now = datetime.now()

    for line in reversed(lines):
        if "new listening endpoint detected" not in line.lower():
            continue

        match = re.search(
            r"\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\]",
            line
        )

        if not match:
            continue

        try:
            event_time = datetime.strptime(
                match.group(1), "%Y-%m-%d %H:%M:%S"
            )
            age = (now - event_time).total_seconds()

            if 0 <= age <= seconds:
                return True

        except ValueError:
            continue

    return False


def has_recent_security_alert(lines, seconds=300):
    """Return True for a recent timestamped Guard security warning."""
    now = datetime.now()

    for line in reversed(lines):
        if "SECURITY WARNING:" not in line:
            continue

        match = re.search(
            r"\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\]",
            line
        )
        if not match:
            continue

        try:
            event_time = datetime.strptime(
                match.group(1), "%Y-%m-%d %H:%M:%S"
            )
            age = (now - event_time).total_seconds()
            if 0 <= age <= seconds:
                return True
        except ValueError:
            continue

    return False


def has_five_minutes_of_low_activity(history_rows, now=None):
    """Require at least five minutes of continuous low CPU and load samples."""
    if not history_rows:
        return False

    now = now or datetime.now()
    samples = []

    for row in history_rows:
        try:
            timestamp = datetime.strptime(
                row.get("timestamp", ""), "%Y-%m-%d %H:%M:%S"
            )
            age = (now - timestamp).total_seconds()

            if 0 <= age <= 300:
                cpu = float(row.get("cpu_pct", ""))
                load = float(row.get("load1", ""))
                samples.append((timestamp, cpu, load))
        except (ValueError, TypeError):
            continue

    if len(samples) < 5:
        return False

    samples.sort(key=lambda item: item[0])

    # The window must cover the full five minutes and include a fresh sample.
    if (now - samples[0][0]).total_seconds() < 295:
        return False

    if (now - samples[-1][0]).total_seconds() > 15:
        return False

    return all(cpu < 5 and load < 1 for _, cpu, load in samples)


def choose_mood(metrics, brain, integrity, guard_alerts, history_rows=None):
    """Choose Latifa's mood using the project requirements."""

    if not metrics:
        return {
            "name": "Worried",
            "emoji": "😟",
            "message": "I am waiting for reliable system measurements."
        }

    if (
        integrity.get("status") != "ok"
        or has_recent_security_alert(guard_alerts)
        or has_recent_listener_alert(guard_alerts)
    ):
        return {
            "name": "Scared",
            "emoji": "😨",
            "message": "I detected a recent security event or file-integrity problem."
        }

    temperature = metrics.get("temp_c")
    if temperature is not None and temperature >= 80:
        return {
            "name": "Feverish",
            "emoji": "🤒",
            "message": "The CPU temperature is unusually high."
        }

    disk_free = metrics.get("disk_free_gb")
    if disk_free is not None and disk_free < 10:
        return {
            "name": "Hungry",
            "emoji": "🍽️",
            "message": "I need more free disk space."
        }

    cpu = metrics.get("cpu_pct")
    load = metrics.get("load1")
    core_count = os.cpu_count() or 1

    if (
        (cpu is not None and cpu >= 80)
        or (load is not None and load >= core_count)
    ):
        return {
            "name": "Tired",
            "emoji": "🥱",
            "message": "CPU usage or system load is too high."
        }

    if brain.get("status") in ("warning", "error", "insufficient_data"):
        return {
            "name": "Worried",
            "emoji": "😟",
            "message": brain.get(
                "reason", "The Brain predicts a possible system problem."
            )
        }

    if has_five_minutes_of_low_activity(history_rows or []):
        return {
            "name": "Sleeping",
            "emoji": "😴",
            "message": "The system has remained quiet for at least five minutes."
        }

    return {
        "name": "Happy",
        "emoji": "😊",
        "message": "Your system is running within its normal limits."
    }


@app.get("/")
def dashboard():
    return render_template("index.html")


@app.get("/api/status")
def api_status():
    rows = read_history()
    metrics = get_latest_metrics(rows)

    brain = get_brain_prediction()
    integrity = check_integrity()

    collector_alerts = read_last_lines(COLLECTOR_ALERTS)
    guard_alerts = read_last_lines(GUARD_ALERTS)

    mood = choose_mood(metrics, brain, integrity, guard_alerts, rows)

    return jsonify({
        "collector": collector_status(metrics),
        "metrics": metrics,
        "brain": brain,
        "integrity": integrity,
        "collector_alerts": collector_alerts[-10:],
        "guard_alerts": guard_alerts[-10:],
        "mood": mood,
        "history_records": len(rows)
    })




@app.get("/report")
def html_report():
    """Display system measurements collected during the last 60 minutes."""
    rows = read_history()
    now = datetime.now()
    cutoff = now.timestamp() - 3600
    recent_rows = []

    for row in rows:
        try:
            sample_time = datetime.strptime(
                row.get("timestamp", ""), "%Y-%m-%d %H:%M:%S"
            )
            if cutoff <= sample_time.timestamp() <= now.timestamp():
                recent_rows.append(row)
        except (ValueError, TypeError):
            continue

    return render_template(
        "report.html",
        rows=recent_rows,
        generated_at=now.strftime("%Y-%m-%d %H:%M:%S"),
        period_start=datetime.fromtimestamp(cutoff).strftime("%Y-%m-%d %H:%M:%S")
    )


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=False)
