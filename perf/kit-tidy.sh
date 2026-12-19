#!/bin/bash
# perf/kit-tidy.sh : the perf kit on the handheld slimmed: the test ROMs, the binaries, the run outputs (sound taps,
# frame dumps), the per-game save and state folders and the scratch files go (all pushed again by the scripts that need
# them); the run script, the owner's save and state copies (golden/), the key injector and the logs stay. Nothing of the
# owner's is touched (the saves and states of /data/saves/nds and /data/states/nds are not under this folder). Literal paths.
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
K=/data/bananads/prof
$S "pgrep -a bananads | head -2; echo mounts: \$(grep -c -E 'nds/P.Pokemon|usr/bin/bananads|nds-per-game-shader' /proc/mounts); du -sh $K | cut -f1"
$S "rm -rf /data/bananads/prof/roms/cvportrait.nds /data/bananads/prof/roms/layton1.nds /data/bananads/prof/roms/mkds.nds /data/bananads/prof/roms/mphunters.nds /data/bananads/prof/roms/nsmb.nds /data/bananads/prof/roms/zeldaph.nds"
$S "rm -rf /data/bananads/prof/bin/baseline /data/bananads/prof/bin/cap2 /data/bananads/prof/bin/cap3 /data/bananads/prof/bin/cap4 /data/bananads/prof/bin/final /data/bananads/prof/bin/gpubench /data/bananads/prof/bin/seqd"
$S "rm -rf /data/bananads/prof/out"
$S "rm -rf /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph /data/bananads/prof/saves-mphunters /data/bananads/prof/states-mphunters"
$S "rm -rf /dev/shm/seq /dev/shm/bananads-perf"
$S "find /data/bananads/prof/scratch -mindepth 1 -delete"
$S "echo --- after:; du -sh $K | cut -f1; ls $K | tr '\n' ' '; echo; ls $K/bin $K/roms 2>/dev/null | wc -l; echo mounts: \$(grep -c -E 'nds/P.Pokemon|usr/bin/bananads|nds-per-game-shader' /proc/mounts); ls /data/banana/bananads.env 2>&1 | head -1"
echo "--- the owner's saves and states (untouched; their times):"
$S "ls -la --time-style=+%m-%d_%H:%M /data/saves/nds /data/states/nds | grep -v '^total' | awk '{print \$5, \$6, \$7, \$8, \$9, \$10}'"
echo KIT_TIDY_DONE
