#!/system/bin/sh
for c in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo schedutil > "$c" 2>/dev/null; done
start thermal-engine 2>/dev/null
settings put global window_animation_scale 1 2>/dev/null
settings put global transition_animation_scale 1 2>/dev/null
settings put global animator_duration_scale 1 2>/dev/null
cmd power set-fixed-performance-mode-enabled false 2>/dev/null
echo 60 > /proc/sys/vm/swappiness 2>/dev/null
