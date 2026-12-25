#!/usr/bin/env bash
PREV_RX=$(awk '/ens|eth/ {sum+=$2} END {print sum+0}' /proc/net/dev)
PREV_TX=$(awk '/ens|eth/ {sum+=$10} END {print sum+0}' /proc/net/dev)
PREV_DISK=$(awk '$3 ~ /^(sda|sdb|nvme0n1)$/ {r+=$6; w+=$10} END {print (r+w)*512}' /proc/diskstats 2>/dev/null || echo 0)
START_TS=$(date +%s)

while [ "$(tmux list-panes -t pos17 2>/dev/null | wc -l)" -ge 2 ]; do
  sleep 1
  NOW_TS=$(date +%s)
  ELAPSED=$((NOW_TS - START_TS))
  ELAPSED_FMT=$(printf "%02dh:%02dm:%02ds" $((ELAPSED/3600)) $(((ELAPSED%3600)/60)) $((ELAPSED%60)))

  NOW_RX=$(awk '/ens|eth/ {sum+=$2} END {print sum+0}' /proc/net/dev)
  NOW_TX=$(awk '/ens|eth/ {sum+=$10} END {print sum+0}' /proc/net/dev)
  NOW_DISK=$(awk '$3 ~ /^(sda|sdb|nvme0n1)$/ {r+=$6; w+=$10} END {print (r+w)*512}' /proc/diskstats 2>/dev/null || echo 0)
  RX_MB=$(awk -v n="$NOW_RX" -v p="$PREV_RX" 'BEGIN {printf "%.1f", (n-p)/1048576}')
  TX_MB=$(awk -v n="$NOW_TX" -v p="$PREV_TX" 'BEGIN {printf "%.1f", (n-p)/1048576}')
  IO_MB=$(awk -v n="$NOW_DISK" -v p="$PREV_DISK" 'BEGIN {d=(n-p)/1048576; printf "%.1f", (d<0?0:d)}')
  PREV_RX=$NOW_RX; PREV_TX=$NOW_TX; PREV_DISK=$NOW_DISK

  SRC_USED=$(df -BG /mnt/srcdisk 2>/dev/null | awk 'NR==2 {print $3 "/" $2 " (" $5 ")"}')
  SSD_USED=$(df -BG / 2>/dev/null | awk 'NR==2 {print $3 "/" $2 " (" $5 ")"}')
  LOAD=$(awk '{print $1, $2, $3}' /proc/loadavg)
  RAM=$(free -h | awk '/Mem:/ {print "Used:" $3 " Cache:" $6 " Free:" $4}')

  # Top 3 real-time foreground & background worker processes (shows brotli, ota_from_target, clang++, r8, javac, ld.lld, mke2fs, signapk!)
  TOP_BG=$(ps -eo pcpu,pmem,etime,comm,args --sort=-pcpu --no-headers | grep -vE 'ps -eo|live_dash|tmux|sshd|systemd|kworker' | head -n 3 | awk '{
    cmd=$4; arg="";
    for(i=5;i<=NF;i++){ if($i ~ /\.(cpp|cc|c|java|jar|br|dat|img|zip|o|so|ko)$/){ n=split($i,a,"/"); arg=a[n]; break } }
    printf "%s(%s%%CPU,%s%s) ", cmd, $1, $3, (arg!=""?":"arg:"")
  }' | cut -c1-112)

  LAST_LOG=$(tail -n 1 ~/pixelos17_build.log 2>/dev/null | tr -d '\r' | cut -c1-108)
  printf "\033[H\033[2J"
  printf "\033[1;36m[LIVE FULL-ACTIVITY TELEMETRY | 1s REFRESH]\033[0m UTC: %s | Elapsed: %s | Disk I/O: %s MB/s | Net RX/TX: %s/%s MB/s\n" "$(date -u +%H:%M:%S)" "$ELAPSED_FMT" "$IO_MB" "$RX_MB" "$TX_MB"
  printf "\033[1;32mCPU Load (12c):\033[0m %-16s | \033[1;32mRAM:\033[0m %-34s | \033[1;32msrc:\033[0m %-14s | \033[1;32mout:\033[0m %s\n" "$LOAD" "$RAM" "${SRC_USED:-mounting}" "$SSD_USED"
  printf "\033[1;33mLive Workers (FG+BG):\033[0m %s\n" "${TOP_BG:-idle}"
  printf "\033[1;35mForeground Stream   :\033[0m %s" "$LAST_LOG"
done
