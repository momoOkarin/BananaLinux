#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/qemu-cap-pics.sh <binary> <rom> [<rom>...])
# The pictures the panels would get, a capture game under qemu (qemu-cap.sh's settings: the 2D thread, 4x, Gengis),
# with render.cap_native off (unit A's captured lines drawn on the emulator's thread, hi-res) and on (unit A's lines
# for the screen drawn by the 2D thread): a dump of both screens every 150 frames, compared file by file. The same
# emulation at every frame (qemu-cap-check.sh), so the same frame is the same picture or a line differs
set -u
P=/mnt/e/bananaos/.ref/perf
BIN=$1; shift
Q=/home/qianj/ffwork/perf/q
for rom in "$@"; do
    echo "=== $rom"
    for mode in off on; do
        rm -rf $Q/pics-$rom-$mode
        bash $P/qemu-cap.sh "$BIN" "pics-$rom-$mode" 1500 $rom --set render.cap_native=$mode --set headless.dump_dir=$Q/pics-$rom-$mode --set headless.dump_every=150 > /dev/null 2>&1
    done
    n=0; bad=0
    for f in $Q/pics-$rom-off/*.ppm; do
        b=$(basename $f); n=$((n+1))
        if cmp -s $f $Q/pics-$rom-on/$b; then :; else bad=$((bad+1)); echo "   $b DIFFERS"; fi
    done
    echo "   $n pictures compared, $bad differ ($(ls -la $Q/pics-$rom-on/ | head -4 | tail -1 | awk '{print $5}') bytes each)"
done
echo CAP_PICS_DONE
