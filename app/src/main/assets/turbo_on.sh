#!/system/bin/sh
for c in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo performance > "$c" 2>/dev/null; done
stop thermal-engine 2>/dev/null; stop mtkthermal 2>/dev/null
setprop debug.hwui.renderer skiagl 2>/dev/null
settings put global window_animation_scale 0 2>/dev/null
settings put global transition_animation_scale 0 2>/dev/null
settings put global animator_duration_scale 0 2>/dev/null
cmd power set-fixed-performance-mode-enabled true 2>/dev/null
echo 20 > /proc/sys/vm/swappiness 2>/dev/null
echo 1 > /proc/sys/vm/overcommit_memory 2>/dev/null
