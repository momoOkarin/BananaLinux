#!/bin/bash
# perf/final-device.sh : the final build (perf/push/final) on the handheld, in turn, one device queue:
#  1. the FPS counter's pictures on the owner's scene (queue12.sh: normal speed with the defaults and with
#     kms.autoskip=off, fast-forward 3x; the dumps come back as PNGs)
#  2. Pokémon White: the sound tap of 45 emulated seconds of fast-forward and the 3D checksums against the 0.8.0.4
#     baseline's (validate.sh; the kit's copy of the owner's save put back first)
#  3. the six games' fast-forward 3x against the baseline, the sound compared (queue7b.sh; without the own-shader runs)
#  4. the two capture games with the final build: fast-forward 3x and the capture self-check (queue15.sh), and Zelda's
#     fast-forward held for 150 s from 50 °C (what the speed settles at when the SoC is warm)
cd /e/bananaos/.ref/perf
[ -f push/final ] || { echo "no push/final"; exit 1; }
K=/data/bananads/prof
S="ssh -i $HOME/.ssh/id_ed25519 -o BatchMode=yes root@192.168.5.12"
echo "=== 1. the FPS counter"
BIN=final T=fin bash queue12.sh
echo "=== 2. Pokémon White against the baseline"
$S "cat > \"$K/saves/P Pokemon Gen5 白(RPG).sav\"" < ../roms/saves/white.sav
bash validate.sh final final 2>&1 | grep -E "emulated/s|AUDIO|CRC|DIFFERS|VALIDATE"
echo "=== 3. six games, fast-forward 3x"
BIN=final OWNGAMES= bash queue7b.sh
echo "=== 4. the capture games"
BIN=final MODES="ff verify" bash queue15.sh
$S "rm -rf /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph; mkdir -p /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph"
TMAX=500 SOAK=30 OVERLAY="$K/roms/zeldaph.nds" bash dev.sh final p18-zeldaph-ff-long 150 15 kms.ff_speed=3 kms.ff_auto=1 kms.stats=120 cpugov.min_khz=1608000 cpugov.max_khz=1608000 wifi.dns=off rtc.fixed=2026-12-19_20:00:00 "BANANADS_SAVE_DIR=$K/saves-zeldaph" "BANANADS_STATE_DIR=$K/states-zeldaph" > /dev/null 2>&1
echo "--- Zelda, fast-forward 3x held for 150 s"
python sum1.py p18-zeldaph-ff-long | sed -n '1,4p' | cut -c1-420
grep -a -h -E "^\[gengis\] the emulator" runs/p18-zeldaph-ff-long/logs/p18-zeldaph-ff-long.log | cut -c20-160
$S "rm -rf /data/bananads/prof/saves-zeldaph /data/bananads/prof/states-zeldaph; echo mounts left: \$(grep -c nds/P.Pokemon /proc/mounts) \$(grep -c usr/bin/bananads /proc/mounts)"
echo FINAL_DEVICE_DONE
