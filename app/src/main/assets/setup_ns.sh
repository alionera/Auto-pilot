#!/data/data/com.termux/files/usr/bin/bash
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:$PATH
N=${1:-6}
command -v ip >/dev/null && ip netns list >/dev/null 2>&1 || { echo "iproute2 missing: pkg install iproute2"; exit 1; }
mkdir -p /var/run/netns 2>/dev/null
mountpoint -q /var/run/netns || mount -t tmpfs tmpfs /var/run/netns 2>/dev/null
mount --make-shared /var/run/netns 2>/dev/null
mkdir -p /etc/netns 2>/dev/null

IF=$(ip route | awk '/default/{print $5; exit}')
FULL=$(ip -6 addr show dev "$IF" scope global 2>/dev/null | grep -oE 'inet6 2[0-9a-f]{3}:[0-9a-f:]+/[0-9]+' | head -1 | cut -d' ' -f2)
[ -z "$FULL" ] && { echo "NO_IPV6 on ${IF:-none}"; exit 1; }
ADDR=${FULL%/*}; PLEN=${FULL#*/}
echo "addr=$ADDR/$PLEN iface=$IF"

sysctl -w net.ipv6.conf.all.forwarding=1 >/dev/null 2>&1 || echo 1 > /proc/sys/net/ipv6/conf/all/forwarding 2>/dev/null
echo 1 > /proc/sys/net/ipv6/conf/$IF/forwarding 2>/dev/null
h() { printf '%x' $((RANDOM % 65536)); }

B1=$(echo "$ADDR" | cut -d: -f1); B2=$(echo "$ADDR" | cut -d: -f2)
B3=$(echo "$ADDR" | cut -d: -f3); B4=$(echo "$ADDR" | cut -d: -f4); B4=${B4:-0}

build() {
  local mode=$1 i C4 PFX A
  for i in $(seq 1 "$N"); do
    ip netns del sg$i 2>/dev/null; ip link del v$i 2>/dev/null
    ip netns add sg$i || { echo "netns add fail (CONFIG_NET_NS?)"; return 1; }
    ip link add v$i type veth peer name p$i || { echo "veth fail"; return 1; }
    ip link set p$i netns sg$i || { echo "veth move fail"; return 1; }
    ip -6 addr add fe80::1/64 dev v$i nodad 2>/dev/null
    ip link set v$i up
    ip netns exec sg$i ip link set lo up
    ip netns exec sg$i ip link set p$i up
    if [ "$mode" = subnet ] && [ "$PLEN" -le 56 ]; then
      C4=$(printf '%x' $(( (16#$B4 + i) % 65536 )))
      PFX="$B1:$B2:$B3:$C4"
    else
      PFX="$B1:$B2:$B3:$B4"
    fi
    A="$PFX:$(h):$(h):$(h):$(h)"
    ip netns exec sg$i ip -6 addr add "$A/128" dev p$i nodad
    ip netns exec sg$i ip -6 route add default via fe80::1 dev p$i 2>/dev/null
    mkdir -p /etc/netns/sg$i 2>/dev/null && printf 'nameserver 2606:4700:4700::1111\nnameserver 2620:fe::fe\n' > /etc/netns/sg$i/resolv.conf 2>/dev/null
    echo "$PFX" > /data/local/tmp/sg_pfx_$i
    echo "$A" > /data/local/tmp/sg_a_$i
    echo "ns sg$i -> $A"
  done
}

test1() { sleep 1; ip netns exec sg1 curl -s -6 --max-time 12 https://api64.ipify.org; echo; }

if [ "$PLEN" -le 56 ]; then
  if build subnet && test1; then echo "MODE subnet (har instance alag /64, prefix /$PLEN)"; exit 0; fi
  echo "subnet fail -> hostbit"
fi
build hostbit || exit 1
if test1; then echo "MODE hostbit (sab ek /64, host-bits rotate)"; exit 0; fi
echo "V6 SELF-TEST FAIL"
exit 1
