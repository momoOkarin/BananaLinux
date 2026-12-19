#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/qemu-cap-check.sh <binary> <tag-prefix> <frames> <rom>)
# Is a capture game emulated the same with render.cap_native on and off? (qemu-cap.sh: the 2D thread, 4x, Gengis.) Three
# runs from boot: the build with the setting off (the old way), with it on, with it on again (a run of the same
# configuration gives the same bytes: if not, the comparison says nothing); the RAM, VRAM and sound of each pair compared.
set -u
P=/mnt/e/bananaos/.ref/perf
BIN=$1; T=$2; N=$3; ROM=$4
Q=/home/qianj/ffwork/perf/q
bash $P/qemu-cap.sh "$BIN" "$T-off" $N $ROM --set render.cap_native=off
bash $P/qemu-cap.sh "$BIN" "$T-on" $N $ROM --set render.cap_native=on
bash $P/qemu-cap.sh "$BIN" "$T-on2" $N $ROM --set render.cap_native=on
for f in ram vram audio; do
    if cmp -s $Q/$T-on/$f $Q/$T-on2/$f; then echo "$f: the two runs with it on are the same ($(stat -c %s $Q/$T-on/$f) bytes)"; else echo "$f: TWO RUNS WITH IT ON DIFFER (the comparison below says nothing)"; fi
done
for f in ram vram audio; do
    if cmp -s $Q/$T-off/$f $Q/$T-on/$f; then echo "$f: off and on IDENTICAL ($(stat -c %s $Q/$T-off/$f) bytes)"; else echo "$f: off and on DIFFER: $(cmp $Q/$T-off/$f $Q/$T-on/$f 2>&1 | head -1)"; fi
done
echo CAP_CHECK_DONE
