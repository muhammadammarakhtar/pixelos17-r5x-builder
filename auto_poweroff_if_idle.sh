#!/usr/bin/env bash
# Permanently protects student GCP credits even outside active tmux builds:
# If no build (pos17 / siso / ninja / soong_ui) and no file transfer (scp / sftp)
# runs for 12 minutes (e.g. if AI quota pauses mid-diagnosis), automatically powers
# off the VM (TERMINATED = INR 0/hr compute cost) while keeping 100% of disk intact.
PIDFILE="$HOME/auto_poweroff_idle.pid"
if [ -f "$PIDFILE" ]; then
  OLD_PID=$(cat "$PIDFILE" 2>/dev/null || true)
  if [ -n "$OLD_PID" ] && [ "$OLD_PID" != "$$" ]; then
    kill "$OLD_PID" 2>/dev/null || true
  fi
fi
echo "$$" > "$PIDFILE"
touch "$HOME/.last_agent_activity"

while true; do
  sleep 60
  if tmux has-session -t pos17 2>/dev/null || pgrep -fa '05_gcp_autonomous_master_build|siso|ninja|soong_ui|scp|sftp-server|tail -c \+' >/dev/null 2>&1; then
    touch "$HOME/.last_agent_activity"
    continue
  fi
  NOW=$(date +%s)
  LAST=$(stat -c %Y "$HOME/.last_agent_activity" 2>/dev/null || echo "$NOW")
  IDLE=$((NOW - LAST))
  if [ "$IDLE" -ge 720 ]; then
    echo "[IdleGuard $(date -u)] VM idle for ${IDLE}s with no active build/SCP; powering off (TERMINATED = INR 0/hr) to protect credits!" >> "$HOME/pixelos17_build.log"
    sudo shutdown -h now
    exit 0
  fi
done
