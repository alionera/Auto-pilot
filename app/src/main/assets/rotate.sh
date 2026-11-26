#!/data/data/com.termux/files/usr/bin/bash
export PATH=/data/data/com.termux/files/usr/bin:/system/bin:$PATH
i=$1
PFX=$(cat /data/local/tmp/sg_pfx_$i 2>/dev/null); [ -z "$PFX" ] && exit 0
OLD=$(cat /data/local/tmp/sg_a_$i 2>/dev/null)
h() { printf '%x' $((RANDOM % 65536)); }
A="$PFX:$(h):$(h):$(h):$(h)"
[ -n "$OLD" ] && ip netns exec sg$i ip -6 addr del "$OLD/128" dev p$i 2>/dev/null
ip netns exec sg$i ip -6 addr add "$A/128" dev p$i nodad 2>/dev/null || exit 0
echo "$A" > /data/local/tmp/sg_a_$i
