#!/bin/bash
# (run inside WSL) perf/wsl-sizes.sh : what the work area under ~/ffwork holds (before and after a tidy-up)
cd /home/qianj/ffwork 2>/dev/null || { echo "no ~/ffwork"; exit 1; }
du -sh . 2>/dev/null
du -sh * .[!.]* 2>/dev/null | sort -rh | head -30
echo "--- perf/"
du -sh perf/* 2>/dev/null | sort -rh | head -30
echo "--- perf/q"
du -sh perf/q/* 2>/dev/null | sort -rh | head -12
df -h /home | tail -1
