#!/bin/bash
# perf/queue17.sh : queue16b's finding, checked where it matters. In fast-forward the emulator's thread did better to
# wait for a Gengis bin than to draw one itself (render.gengis_help=0: Zelda 64.4 and 53.2 emulated frames a second
# with the default, 69.9 and 67.7 without the helping, two passes over the same frames), while at normal speed the
# helping is worth 14-18%. Does it hold in Pokémon White (the owner's scene, the state restored) and in Metroid Prime
# Hunters (from boot, with folders of its own), in fast-forward 3x with the release defaults, the clock at 1608 MHz,
# every run 40 s from 50 °C after the soak? The default and help=0 in turn, PASSES times.
#   env BIN=cap4 PASSES=2
cd /e/bananaos/.ref/perf
BIN=${BIN:-cap4}
PASSES=${PASSES:-2}
K=/data/bananads/prof
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
COMMON="kms.ff_speed=3 kms.ff_auto=300 kms.stats=120 cpugov.min_khz=1608000 cpugov.max_khz=1608000 wifi.dns=off rtc.fixed=2026-12-19_20:00:00"
sum() {   # sum <run>: the windows after the first: emulated frames a second, mean (least-most), drawn, the threads
    python - "$1" <<'PY'
import re, sys, os
run = sys.argv[1]
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'runs', run)
log = open(os.path.join(R, 'logs', run + '.log'), errors='replace').read()
w = [(float(a), float(b)) for a, b in re.findall(r'frames shown in [\d.]+ s \(([\d.]+)/s\), ([\d.]+) emulated', log)][1:]
rep = open(os.path.join(R, 'report.txt'), errors='replace').read()
th = dict((n, float(v)) for v, n in re.findall(r'^\s*([\d.]+) ms/s\s+(\S+)\s*$', rep, re.M))
emu = [b for _, b in w]
print('%-22s emu %5.1f (%.0f-%.0f, %d windows)  drawn %4.1f  threads ms/s: emu %4.0f gengis %4.0f 2d %3.0f' % (
    run, sum(emu) / len(emu), min(emu), max(emu), len(emu), sum(a for a, _ in w) / len(w), th.get('bds-emu', 0), th.get('bds-gengis', 0), th.get('bananads-2d', 0)))
PY
}
$S "rm -rf /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters; mkdir -p /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters"
[ -f push/$BIN ] && scp -q -i $HOME/.ssh/id_ed25519 -o BatchMode=yes push/$BIN root@192.168.5.12:$K/bin/$BIN
$S "chmod 755 $K/bin/$BIN; sha256sum $K/bin/$BIN | cut -c1-16"
for ((p = 1; p <= PASSES; p++)); do
    for v in "def:" "help0:render.gengis_help=0"; do
        n=${v%%:*}; x=${v#*:}
        TMAX=500 SOAK=30 bash dev.sh $BIN "p17-white-ff-$n-p$p" 40 20 $COMMON $x > /dev/null 2>&1
        sum "p17-white-ff-$n-p$p"
        TMAX=500 SOAK=30 OVERLAY="$K/roms/mphunters.nds" bash dev.sh $BIN "p17-mphunters-ff-$n-p$p" 40 10 $COMMON $x "BANANADS_SAVE_DIR=$K/saves-mphunters" "BANANADS_STATE_DIR=$K/states-mphunters" > /dev/null 2>&1
        sum "p17-mphunters-ff-$n-p$p"
    done
done
unset OVERLAY
$S "rm -rf /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters; echo mounts left: \$(grep -c nds/P.Pokemon /proc/mounts) \$(grep -c usr/bin/bananads /proc/mounts)"
echo QUEUE17_DONE
