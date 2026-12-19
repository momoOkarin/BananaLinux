#!/bin/bash
# perf/queue14c.sh : the emulator's thread profiled (prof.hz) in a capture game with render.cap_native on: where its
# time goes now that the captured lines are native (queue14 profiled the old way). From boot under Pokémon White's path
# with the game's own empty save and state folders, 15 s to settle, 25 s sampled, from at most 60 C (fast-forward from
# the first frame unless MODE=ns).
#   env BIN=cap2 GAME=zeldaph MODE=ff|ns EXTRA="k=v ..."
cd /e/bananaos/.ref/perf
BIN=${BIN:-cap2}
GAME=${GAME:-zeldaph}
MODE=${MODE:-ff}
K=/data/bananads/prof
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
SCP="scp -q -i $HOME/.ssh/id_ed25519 -o BatchMode=yes"
BASE="cpugov.min_khz=1608000 cpugov.max_khz=1608000 kms.stats=60 wifi.dns=off rtc.fixed=2026-12-19_20:00:00"
if [ "$MODE" = ff ]; then X="kms.ff_speed=3 kms.ff_auto=1"; T=600; else X=""; T=600; fi
$S "mkdir -p $K/bin $K/roms $K/out $K/saves $K/states $K/scratch $K/logs $K/saves-$GAME $K/states-$GAME"
[ -f push/$BIN ] && $SCP push/$BIN root@192.168.5.12:$K/bin/$BIN
$S "[ -f $K/roms/$GAME.nds ]" || $SCP "../roms/regress/$GAME.nds" root@192.168.5.12:$K/roms/$GAME.nds
$S "chmod 755 $K/bin/$BIN; rm -rf $K/saves-$GAME $K/states-$GAME; mkdir -p $K/saves-$GAME $K/states-$GAME; sha256sum $K/bin/$BIN | cut -c1-16"
r="p14c-$GAME-$MODE"
TMAX=$T SOAK=30 OVERLAY="$K/roms/$GAME.nds" bash dev.sh $BIN "$r" 25 15 $BASE $X prof.hz=1000 prof.lr=on prof.syms=$K/bin/$BIN ${EXTRA:-} \
    "BANANADS_SAVE_DIR=$K/saves-$GAME" "BANANADS_STATE_DIR=$K/states-$GAME" > /dev/null 2>&1
python sum1.py "$r" | sed -n '1,4p' | cut -c1-260
grep -a -h -E "^\[2d\] 2D thread" runs/$r/logs/$r.log | sed -E 's/.*jobs, //' | cut -c1-200
grep -a -h -E "^\[prof\] (#| [0-9.]+%)" runs/$r/logs/$r.log | grep -a -v -E "callers|of it" | cut -c1-200 | head -100
$S "rm -rf $K/saves-$GAME $K/states-$GAME"
echo QUEUE14C_DONE
