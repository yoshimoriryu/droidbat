#!/bin/sh
# Launch the built app, let it settle, then measure CPU time and memory over a window.
# Budget: < 1% CPU, < 50 MB. Also reports the CPU cost of one check (adb children included).
set -eu
cd "$(dirname "$0")/.."
SETTLE=${SETTLE:-15}
WINDOW=${WINDOW:-60}
MAX_CPU_PCT=${MAX_CPU_PCT:-1}
MAX_MB=${MAX_MB:-50}

pkill -x DroidBat 2>/dev/null || true
open build/DroidBat.app
sleep 2
pid=$(pgrep -x DroidBat)
sleep "$SETTLE"

cpu_s() { ps -o time= -p "$pid" | awk -F'[:.]' '{ print ($1*60 + $2) + ("0." $3) }'; }
t0=$(cpu_s)
sleep "$WINDOW"
t1=$(cpu_s)
# phys_footprint = memory the app owns (RSS also counts shared system frameworks)
mb_peak=$(footprint -p "$pid" | awk '/phys_footprint_peak/ {
  v = $2; u = $3
  if (u == "KB") v /= 1024; else if (u == "GB") v *= 1024; else if (u == "B") v /= 1048576
  print v }')

awk -v a="$t0" -v b="$t1" -v w="$WINDOW" -v mb="$mb_peak" -v maxc="$MAX_CPU_PCT" -v maxm="$MAX_MB" 'BEGIN {
  pct = (b - a) / w * 100
  printf "cpu %.3fs over %ds (%.2f%%), peak footprint %.1f MB\n", b - a, w, pct, mb
  if (pct >= maxc || mb >= maxm) { print "FAIL: over budget"; exit 1 }
  print "OK: within budget"
}'

# One check = what the app runs every few minutes. `time` counts waited-for children (adb).
echo "one check:"
/usr/bin/time -p .build/release/DroidBat --print 2>&1 | awk '/^(user|sys)/ { cpu += $2 } !/^(real|user|sys)/ { print "  " $0 } END { printf "  cpu %.2fs per check\n", cpu }'
