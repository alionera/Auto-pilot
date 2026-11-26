#!/data/data/com.termux/files/usr/bin/bash
cd "$(dirname "$0")"
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:$PATH
export PREFIX=/data/data/com.termux/files/usr
export LD_LIBRARY_PATH=$PREFIX/lib
export HOME=/data/data/com.termux/files/home
export TMPDIR=/data/local/tmp
source sg.env

[ -d node_modules/puppeteer-core ] || npm i --silent --no-audit --no-fund puppeteer-core@23
export CHROME=$(command -v chromium)
[ -z "$CHROME" ] && { echo "chromium missing"; exit 1; }

CORES=$(nproc)
BIG=$(( CORES > 4 ? CORES - 4 : 0 ))
BIGSET="$BIG-$((CORES-1))"
echo "chrome=$CHROME n=$N par=$PAR cores=$CORES set=$BIGSET mode=$MODE proxy=${PROXY:-none}"

dumpsys deviceidle disable
svc power stayon true
bash turbo_on.sh

bash setup_ns.sh "$N" || { echo "NO_IPV6 -> ipv4 fallback"; bash fallback_ipv4.sh; }

spawn() {
  local i=$1
  if ip netns list 2>/dev/null | grep -q "sg$i"; then
    ip netns exec sg$i taskset -c "$BIGSET" node worker.js "$i" >> "worker_$i.log" 2>&1 &
  else
    taskset -c "$BIGSET" node worker.js "$i" >> "worker_$i.log" 2>&1 &
  fi
  sleep 0.6
  local p=$(pgrep -f "worker[.]js $i\$" | head -1)
  if [ -n "$p" ]; then
    renice -10 -p "$p" >/dev/null 2>&1
    ionice -c 1 -n 0 -p "$p" >/dev/null 2>&1
  fi
}

while true; do
  if [ -f paused ]; then
    echo "$(date +%T) paused"
    pgrep -f "worker[.]js" >/dev/null && { pkill -f "worker[.]js"; echo "$(date +%T) workers band"; }
    sleep 3; continue
  fi
  T=$(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)
  T=$(( ${T:-0} / 1000 ))
  if [ "$T" -gt "$MAX_TEMP" ]; then
    echo "$(date +%T) HOT ${T}C — rest ${DUTY_OFF}m"
    pkill -f "worker[.]js"
    sleep $((DUTY_OFF * 60)); continue
  fi
  FREE=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
  if [ "${FREE:-999}" -lt 260 ]; then echo "$(date +%T) RAM ${FREE}MB — spawn ruka"; sleep 20; continue; fi
  for i in $(seq 1 "$N"); do
    pgrep -f "worker[.]js $i\$" >/dev/null || spawn "$i"
  done
  sleep $((RANDOM % 6 + 4))
done
