#!/usr/bin/env bash
PREV_RX=$(awk '/ens|eth/ {sum+=$2} END {print sum+0}' /proc/net/dev)
while [ "$(tmux list-panes -t pos17 2>/dev/null | wc -l)" -ge 2 ]; do
  sleep 1
  NOW_RX=$(awk '/ens|eth/ {sum+=$2} END {print sum+0}' /proc/net/dev)
  DIFF_MB=$(awk -v n="$NOW_RX" -v p="$PREV_RX" 'BEGIN {printf "%.1f", (n-p)/1048576}')
  PREV_RX=$NOW_RX
  SRC_USED=$(df -BG /mnt/srcdisk 2>/dev/null | awk 'NR==2 {print $3 "/" $2 " (" $5 ")"}')
  SSD_USED=$(df -BG / 2>/dev/null | awk 'NR==2 {print $3 "/" $2 " (" $5 ")"}')
  LOAD=$(awk '{print $1, $2, $3}' /proc/loadavg)
  RAM=$(free -g | awk '/Mem:/ {print $3 "G/" $2 "G"}')
  GIT_DIRS=$(find /mnt/srcdisk/pixelos17/.repo/project-objects -maxdepth 3 -name "*.git" 2>/dev/null | wc -l)
  PROCS=$(ps -eo comm --no-headers | grep -E '^(git|python3|repo|soong_build|siso|ninja|clang\+\+|clang|rustc|javac|r8|metalava|brotli|ota_from_target|signapk)$' | sort | uniq -c | tr '\n' ' ' | cut -c1-72)
  WD=$(cat ~/credit_watchdog.status 2>/dev/null | sed 's/\[Watchdog /[/')
  LAST_LOG=$(tail -n 1 ~/pixelos17_build.log 2>/dev/null | tr -d '\r' | cut -c1-105)
  printf "\033[H\033[2J"
  printf "\033[1;36m[LIVE TELEMETRY - 1s REFRESH]\033[0m %s\n" "${WD:-Initializing...}"
  printf "\033[1;32mNet RX:\033[0m %6s MB/s | \033[1;32mSynced Git Repos:\033[0m %-5s | \033[1;32msrcdisk:\033[0m %-16s | \033[1;32mssd_out:\033[0m %s\n" "$DIFF_MB" "$GIT_DIRS" "${SRC_USED:-mounting}" "$SSD_USED"
  printf "\033[1;33mCPU Load (12c):\033[0m %-14s | \033[1;33mRAM:\033[0m %-8s | \033[1;33mActive Workers:\033[0m %s\n" "$LOAD" "$RAM" "${PROCS:-idle}"
  printf "\033[1;35mLatest Log:\033[0m %s" "$LAST_LOG"
done