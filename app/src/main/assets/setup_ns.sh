#!/data/data/com.termux/files/usr/bin/bash
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:$PATH
N=${1:-6}
command -v ip >/dev/null && ip netns list >/dev/null 2>&1 || { echo "iproute2 missing: pkg install iproute2"; exit 1; }
mkdir -p /var/run/netns 2>/dev/null
mountpoint -q /var/run/netns || mount -t tmpfs tmpfs /var/run/netns 2>/dev/null
mount --make-shared /var/run/netns 2>/dev/null
mkdir -p /etc/netns 2>/dev/null

IF=$(ip route | awk '/default/{print $5; exit}')
PFX=$(ip -6 addr show dev "$IF" scope global 2>/dev/null \
      | grep -oE 'inet6 2[0-9a-f]{3}:[^ ]*' | head -1 | cut -d' ' -f2 | cut -d/ -f1 | cut -d: -f1-4)
[ -z "$PFX" ] && { echo "NO_IPV6 on ${IF:-none}"; exit 1; }
echo "prefix=$PFX iface=$IF"

sysctl -w net.ipv6.conf.all.forwarding=1 >/dev/null 2>&1 \
  || echo 1 > /proc/sys/net/ipv6/conf/all/forwarding 2>/dev/null
echo 1 > /proc/sys/net/ipv6/conf/$IF/forwarding 2>/dev/null
h() { printf '%x' $((RANDOM % 65536)); }

for i in $(seq 1 "$N"); do
  ip netns del sg$i 2>/dev/null
  ip link del v$i 2>/dev/null
  ip netns add sg$i || { echo "netns add fail (CONFIG_NET_NS?)"; exit 1; }
  ip link add v$i type veth peer name p$i || { echo "veth fail"; exit 1; }
  ip link set p$i netns sg$i || { echo "veth move fail"; exit 1; }
  ip -6 addr add fe80::1/64 dev v$i nodad 2>/dev/null
  ip link set v$i up
  ip netns exec sg$i ip link set lo up
  ip netns exec sg$i ip link set p$i up
  A="$PFX:$(h):$(h):$(h):$(h)"
  ip netns exec sg$i ip -6 addr add "$A/128" dev p$i nodad
  ip netns exec sg$i ip -6 route add default via fe80::1 dev p$i 2>/dev/null
  mkdir -p /etc/netns/sg$i 2>/dev/null \
    && printf 'nameserver 2606:4700:4700::1111\nnameserver 2620:fe::fe\n' > /etc/netns/sg$i/resolv.conf 2>/dev/null
  echo "$PFX" > /data/local/tmp/sg_pfx_$i
  echo "$A"   > /data/local/tmp/sg_a_$i
  echo "ns sg$i -> $A"
done

sleep 1
echo "self-test:"
ip netns exec sg1 curl -s -6 --max-time 12 https://api64.ipify.org || { echo "V6 SELF-TEST FAIL"; exit 1; }
echo ""
