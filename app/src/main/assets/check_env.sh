#!/system/bin/sh
echo "uid: $(id -u)"
echo "---"
for b in node chromium curl; do
  p=$(command -v $b); [ -n "$p" ] && echo "$b: $p" || echo "$b: MISSING"
done
echo "---"
mkdir -p /var/run/netns 2>/dev/null
mountpoint -q /var/run/netns || mount -t tmpfs tmpfs /var/run/netns 2>/dev/null
mount --make-shared /var/run/netns 2>/dev/null
IF=$(ip route | awk '/default/{print $5; exit}')
echo "iface: ${IF:-none}"
V6=$(ip -6 addr show dev "${IF:-lo}" scope global 2>/dev/null | grep -oE 'inet6 2[0-9a-f]{3}:[0-9a-f:]+/[0-9]+' | head -1 | cut -d' ' -f2)
echo "IPV6: ${V6:-NONE}"
PL=${V6#*/}
if [ -n "$V6" ] && [ "${PL:-64}" -le 56 ] 2>/dev/null; then echo "SUBNET: possible (/ $PL — har instance alag /64)"; else echo "SUBNET: nahi (ek hi /64)"; fi
readlink /proc/self/ns/net >/dev/null 2>&1 && echo "NETNS: KERNEL OK" || echo "NETNS: KERNEL ME NAHI"
if ip netns add sgtest 2>/dev/null; then ip netns del sgtest; echo "NETNS: OK"; else echo "NETNS: FAIL"; fi
echo "chromium: $(chromium-browser --version 2>&1 | head -1)"
RAM=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)
echo "RAM: ${RAM}MB"
echo "recommended_N: $(( RAM / 700 ))"
echo "cores: $(nproc)"
echo "thermal: $(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)"
