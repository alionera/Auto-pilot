#!/system/bin/sh
echo "uid: $(id)"
echo "---"
for b in node chromium curl; do
  p=$(command -v $b); [ -n "$p" ] && echo "$b: $p" || echo "$b: MISSING"
done
echo "---"
IF=$(ip route | awk '/default/{print $5; exit}')
echo "iface: $IF"
ip -6 addr show dev "$IF" 2>/dev/null | awk '/inet6 2[0-9a-f]{3}:/{print "IPV6: "$2; f=1} END{if(!f)print "IPV6: NONE"}'
readlink /proc/self/ns/net >/dev/null 2>&1 && echo "NETNS: KERNEL OK" || echo "NETNS: KERNEL ME NAHI"
ip netns add sgtest 2>/dev/null && { ip netns del sgtest; echo "NETNS: OK"; } || echo "NETNS: FAIL"
echo "chromium: $(chromium --version 2>&1 | head -1)"
echo "RAM: $(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)MB"
echo "thermal: $(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)"
