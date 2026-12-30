#!/usr/bin/env bash
# Automatically powers off the GCP VM (dropping CPU/RAM billing to zero while
# preserving the finished signed ROM on disk) if the user's local PC is powered
# off or offline 11 minutes after BUILD_COMPLETE_MARKER_SUCCESS.
PIDFILE="$HOME/auto_poweroff_guard.pid"
if [ -f "$PIDFILE" ]; then
  OLD_PID=$(cat "$PIDFILE" 2>/dev/null || true)
  if [ -n "$OLD_PID" ] && [ "$OLD_PID" != "$$" ]; then
    kill "$OLD_PID" 2>/dev/null || true
  fi
fi
echo "$$" > "$PIDFILE"

# Wait up to 180s for tmux session 'pos17' to be created first (eliminates startup race forever!)
for _ in $(seq 1 90); do
  if tmux has-session -t pos17 2>/dev/null || grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' "$HOME/pixelos17_build.log" 2>/dev/null; then
    break
  fi
  sleep 2
done

while ! grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' "$HOME/pixelos17_build.log" 2>/dev/null; do
  if ! tmux has-session -t pos17 2>/dev/null && ! grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' "$HOME/pixelos17_build.log" 2>/dev/null; then
    sleep 600
    if ! tmux has-session -t pos17 2>/dev/null && ! grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' "$HOME/pixelos17_build.log" 2>/dev/null && ! pgrep -fa 'scp|sftp-server|tail -c \+' >/dev/null 2>&1; then
      echo "[AutoGuard $(date -u)] Session pos17 remained ended for 10m while PC offline; powering off VM to save credits & preserve disk." >> "$HOME/pixelos17_build.log"
      sudo shutdown -h now
      exit 0
    fi
  fi
  sleep 60
done

# Build is 100% complete! Give PC watcher 10 minutes to initiate SCP if PC is online.
sleep 600
while pgrep -fa 'scp|sftp-server|tail -c \+' >/dev/null 2>&1; do
  sleep 30
done
sleep 60
if ! pgrep -fa 'scp|sftp-server|tail -c \+' >/dev/null 2>&1; then
  echo "[AutoGuard $(date -u)] Build 100% complete & PC offline/shut down; powering off VM (STOPPED = 0 compute cost) with signed ROM preserved on disk." >> "$HOME/pixelos17_build.log"
  sudo shutdown -h now
fi
