#!/bin/bash
# Model Download Watchdog
# Ensures download_all.py is alive and making progress.

LOG_FILE="/home/ubuntu/models/download_all.log"
PID_FILE="/home/ubuntu/models/download_all.pid"

while true; do
    if [ ! -f "$PID_FILE" ] || ! ps -p $(cat "$PID_FILE") > /dev/null; then
        echo "[WATCHDOG] download_all.py is NOT running. Restarting..."
        nohup python3 /home/ubuntu/models/download_all.py >> "$LOG_FILE" 2>&1 &
        echo $! > "$PID_FILE"
    else
        # Check if log has been updated in the last 5 minutes
        LAST_MOD=$(stat -c %Y "$LOG_FILE")
        NOW=$(date +%s)
        DIFF=$((NOW - LAST_MOD))
        
        if [ $DIFF -gt 300 ]; then
            echo "[WATCHDOG] No log activity for 5 minutes. Potential stall. Restarting..."
            kill $(cat "$PID_FILE")
            sleep 2
            nohup python3 /home/ubuntu/models/download_all.py >> "$LOG_FILE" 2>&1 &
            echo $! > "$PID_FILE"
        fi
    fi
    sleep 60
done
