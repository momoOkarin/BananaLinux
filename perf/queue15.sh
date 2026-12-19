#!/bin/bash
# perf/queue15.sh : render.cap_native on the handheld (the build BIN, the release plus the capture change), on the two
# games that capture the display every frame, from boot under Pokémon White's path (the overlay), the clock pinned at
# 1608 MHz, from at most 60 C after the soak, 15 s to settle and 25 s read:
#   normal speed with the defaults: does the game keep its 60 now? (queue14b: 38.8 and 45.8)
#   fast-forward 3x from the first frame (queue7b: 38 and 45)
#   render.cap_verify=on at normal speed: the capture's lines the old way, and the native line against quarter 0 of
#   each: a "[2d-verify] cap-native: N lines checked, M differ" line every 65536
# (the game's own, empty save and state folders: by the ROM's path the kit would load Pokémon White's resume state,
# as the first version of this script did: six runs of Pokémon White)
#   env BIN=cap2 GAMES="zeldaph mphunters"
cd /e/bananaos/.ref/perf
BIN=${BIN:-cap2}
GAMES=${GAMES:-"zeldaph mphunters"}
K=/data/bananads/prof
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
SCP="scp -q -i $HOME/.ssh/id_ed25519 -o BatchMode=yes"
NS="cpugov.min_khz=1608000 cpugov.max_khz=1608000 kms.stats=120 wifi.dns=off rtc.fixed=2026-12-19_20:00:00"
FF="kms.ff_speed=3 kms.ff_auto=1 kms.stats=120 cpugov.min_khz=1608000 cpugov.max_khz=1608000 wifi.dns=off rtc.fixed=2026-12-19_20:00:00"
empty() {  # the kit's own save and state folders of the two games, emptied (literal paths)
    $S "rm -rf /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters; mkdir -p /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters"
}
one() {  # one <run> <tmax> <secs> <settings...>
    TMAX=$2 SOAK=30 bash dev.sh $BIN "$1" $3 15 $NS "${@:4}" > /dev/null 2>&1
}
$S "mkdir -p $K/bin $K/roms $K/out $K/saves $K/states $K/scratch $K/logs"
$SCP push/$BIN root@192.168.5.12:$K/bin/$BIN
for g in $GAMES; do $SCP "../roms/regress/$g.nds" root@192.168.5.12:$K/roms/$g.nds; done
$S "chmod 755 $K/bin/$BIN; sha256sum $K/bin/$BIN | cut -c1-16"
for g in $GAMES; do
    empty   # (the kit's own folders of both games, by literal paths)
    export OVERLAY="$K/roms/$g.nds"
    for mode in ${MODES:-ns ff verify}; do   # (env MODES="ns ff")
        r="p15-$g-$mode"
        case $mode in
            ns)     X="" ;;
            ff)     TMAX=500 SOAK=30 OVERLAY="$OVERLAY" bash dev.sh $BIN "$r" 25 15 $FF "BANANADS_SAVE_DIR=$K/saves-$g" "BANANADS_STATE_DIR=$K/states-$g" > /dev/null 2>&1; X="skip" ;;
            verify) X="render.cap_verify=on" ;;
        esac
        if [ "$X" != skip ]; then
            TMAX=600 SOAK=30 OVERLAY="$OVERLAY" bash dev.sh $BIN "$r" 25 15 $NS $X "BANANADS_SAVE_DIR=$K/saves-$g" "BANANADS_STATE_DIR=$K/states-$g" > /dev/null 2>&1
        fi
        echo "=== $g $mode"
        python sum1.py "$r" | sed -n '2,4p' | cut -c1-230
        grep -a -h -E "^\[2d-verify\] cap-native" runs/$r/logs/$r.log | cut -c1-120
        grep -a -h -E "^\[2d\] 2D thread" runs/$r/logs/$r.log | sed -E 's/.*jobs, //' | cut -c1-230
    done
    empty
done
unset OVERLAY
$S "echo mounts left: \$(grep -c nds/P.Pokemon /proc/mounts) \$(grep -c usr/bin/bananads /proc/mounts); ls /data/banana/bananads.env 2>&1 | head -1"
echo QUEUE15_DONE
