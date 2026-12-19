#!/bin/bash
# perf/queue16b.sh : queue16's question again with the runs aligned by game content: what do the 3D render settings
# cost or gain in a capture game (BIN = the capture branch)? From boot, the emulation is the same at every emulated
# frame number, so kms.frame_times=120's blocks (120 emulated frames each, from the first frame) are the same game
# content in every run whatever the speed (queue16's kms.stats windows are 120 *shown* frames: different content in
# each run, which made its runs incomparable). Under Pokémon White's path (the overlay), the clock pinned at 1608
# MHz, from at most 60 C (50 in fast-forward) after the soak, 15 s to settle and 25 s read; PASSES times, in turn:
#   def    the defaults: one render thread woken at a frame's start; the emulator's thread draws a bin itself, instead
#          of waiting, once a render thread has converted the frame (render.gengis_help=1)
#   wake3  render.gengis_wake=3: the three render threads at each frame's start
#   help0  render.gengis_help=0: the emulator's thread waits for its bins
#   both   the two together
# (the game's own, empty save and state folders: by the ROM's path the kit would load Pokémon White's resume state)
#   env BIN=cap4 GAMES="zeldaph" MODES="ns ff" PASSES=2   then: python ftsum.py <game> <mode> [first-block]
cd /e/bananaos/.ref/perf
BIN=${BIN:-cap4}
GAMES=${GAMES:-zeldaph}
MODES=${MODES:-"ns ff"}
PASSES=${PASSES:-1}
K=/data/bananads/prof
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
SCP="scp -q -i $HOME/.ssh/id_ed25519 -o BatchMode=yes"
NS="cpugov.min_khz=1608000 cpugov.max_khz=1608000 kms.stats=120 kms.frame_times=120 wifi.dns=off rtc.fixed=2026-12-19_20:00:00"
FF="kms.ff_speed=3 kms.ff_auto=1 cpugov.min_khz=1608000 cpugov.max_khz=1608000 kms.stats=120 kms.frame_times=120 wifi.dns=off rtc.fixed=2026-12-19_20:00:00"
empty() {  # the kit's own save and state folders of the two games, emptied (literal paths)
    $S "rm -rf /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters; mkdir -p /data/bananads/prof/bin /data/bananads/prof/roms /data/bananads/prof/out /data/bananads/prof/saves /data/bananads/prof/states /data/bananads/prof/scratch /data/bananads/prof/logs /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters"
}
empty
[ -f push/$BIN ] && $SCP push/$BIN root@192.168.5.12:$K/bin/$BIN
for g in $GAMES; do $S "[ -f $K/roms/$g.nds ]" || $SCP "../roms/regress/$g.nds" root@192.168.5.12:$K/roms/$g.nds; done
$S "chmod 755 $K/bin/$BIN; sha256sum $K/bin/$BIN | cut -c1-16"
for g in $GAMES; do
    empty
    export OVERLAY="$K/roms/$g.nds"
    for ((p = 1; p <= PASSES; p++)); do
        for v in "def:" "wake3:render.gengis_wake=3" "help0:render.gengis_help=0" "both:render.gengis_wake=3 render.gengis_help=0"; do
            n=${v%%:*}; x=${v#*:}
            for mode in $MODES; do
                r="p16b-$g-$mode-$n-p$p"
                if [ $mode = ff ]; then TMAX=500 SOAK=30 bash dev.sh $BIN "$r" 25 15 $FF $x "BANANADS_SAVE_DIR=$K/saves-$g" "BANANADS_STATE_DIR=$K/states-$g" > /dev/null 2>&1
                else TMAX=600 SOAK=30 bash dev.sh $BIN "$r" 25 15 $NS $x "BANANADS_SAVE_DIR=$K/saves-$g" "BANANADS_STATE_DIR=$K/states-$g" > /dev/null 2>&1; fi
                echo "=== $g $mode $n pass $p: $(grep -a -c -E '^\[kms\] frame times \(drawn' runs/$r/logs/$r.log) blocks; $(grep -a -h -E '^\[gengis\] the emulator' runs/$r/logs/$r.log | cut -c26-110)"
            done
        done
    done
    empty
done
unset OVERLAY
$S "echo mounts left: \$(grep -c nds/P.Pokemon /proc/mounts) \$(grep -c usr/bin/bananads /proc/mounts); ls /data/banana/bananads.env 2>&1 | head -1"
echo QUEUE16B_DONE
