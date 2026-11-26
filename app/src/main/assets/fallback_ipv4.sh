#!/data/data/com.termux/files/usr/bin/bash
export PATH=/system/bin:$PATH
for i in $(seq 1 10); do
  ip netns del sg$i 2>/dev/null
  ip link del v$i 2>/dev/null
done
cmd connectivity airplane-mode enable; sleep 5
cmd connectivity airplane-mode disable; sleep 25
