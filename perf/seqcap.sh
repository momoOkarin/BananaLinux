#!/bin/bash
# perf/seqcap.sh : the top panel's picture for N frames in a row (kms.frame_dump_seq) of a game on the handheld, with BIN
# (a debug build with the sequence dump), at normal speed: to see what the panel shows frame by frame (Zelda: "the
# picture is clear for a while and blurry for a while"). The dumps go to /dev/shm (the presenter writes them in its
# frame), are copied to the kit's out folder after the run and pulled to runs/<run>/seq/
#   env BIN=seqd GAME=zeldaph AT=22000 N=60 EVERY=1 TMAX=600 EXTRA="render.cap_log=on" bash seqcap.sh
# (the game's own, empty save and state folders: by the ROM's path the kit would load Pokémon White's resume state)
cd /e/bananaos/.ref/perf
BIN=${BIN:-seqd}; GAME=${GAME:-zeldaph}; AT=${AT:-22000}; N=${N:-60}; EVERY=${EVERY:-1}; TMAX=${TMAX:-600}
K=/data/bananads/prof
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
SCP="scp -q -i $HOME/.ssh/id_ed25519 -o BatchMode=yes"
r="seq-$GAME-$AT-$N-$EVERY"
empty() {  # the kit's own save and state folders of the two games, emptied (literal paths)
    $S "rm -rf /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters; mkdir -p /data/bananads/prof/bin /data/bananads/prof/roms /data/bananads/prof/out /data/bananads/prof/saves /data/bananads/prof/states /data/bananads/prof/scratch /data/bananads/prof/logs /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters /dev/shm/seq; rm -f /dev/shm/seq/*"
}
[ -f "../roms/regress/$GAME.nds" ] && $SCP "../roms/regress/$GAME.nds" "root@192.168.5.12:$K/roms/$GAME.nds"
[ -f push/$BIN ] && $SCP push/$BIN root@192.168.5.12:$K/bin/$BIN
$S "chmod 755 $K/bin/$BIN; sha256sum $K/bin/$BIN | cut -c1-16"
empty
TMAX=$TMAX SOAK=30 OVERLAY="$K/roms/$GAME.nds" bash dev.sh $BIN "$r" 40 15 cpugov.min_khz=1608000 cpugov.max_khz=1608000 wifi.dns=off rtc.fixed=2026-12-19_20:00:00 \
    kms.frame_dump=/dev/shm/seq/f kms.frame_dump_at=$AT kms.frame_dump_seq=$N kms.frame_dump_every=$EVERY ${EXTRA:-} \
    "BANANADS_SAVE_DIR=$K/saves-$GAME" "BANANADS_STATE_DIR=$K/states-$GAME" > /dev/null 2>&1
grep -a -h "frame_dump" runs/$r/logs/$r.log | head -3 | cut -c1-110
grep -a -h "frame_dump" runs/$r/logs/$r.log | tail -1 | cut -c1-110
$S "mkdir -p $K/out/$r; mv /dev/shm/seq/* $K/out/$r/ 2>/dev/null; ls $K/out/$r | wc -l"
empty
mkdir -p runs/$r/seq
$SCP -r "root@192.168.5.12:$K/out/$r/*" runs/$r/seq/ 2>/dev/null
$S "rm -rf /data/bananads/prof/out/$r; echo mounts left: \$(grep -c nds/P.Pokemon /proc/mounts) \$(grep -c usr/bin/bananads /proc/mounts)"
ls runs/$r/seq | wc -l
python sum1.py $r | sed -n '1,3p' | cut -c1-300
echo SEQCAP_DONE
