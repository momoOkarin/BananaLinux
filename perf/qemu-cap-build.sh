#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/qemu-cap-build.sh <name>)
# The capture branch built (integ-check: the Pokémon White reference), then the capture games' qemu comparisons on
# push/<name>: on/off and twice (qemu-cap-all.sh), the release binary, undrawn frames with the lazy 3D start, a savestate
# reload, Pokémon White at 4x with its thread (qemu-cap-more.sh), the pictures (qemu-cap-pics.sh)
set -u
P=/mnt/e/bananaos/.ref/perf
N=$1
bash $P/integ-check.sh $N 2>&1 | grep -E "BUILD|EXACT|DIFFERS|INTEG|error|^[0-9a-f]{16}$"
Q=/home/qianj/ffwork/perf/q
mkdir -p $Q/logs
bash $P/qemu-cap-all.sh $P/push/$N 1500 zeldaph mphunters > $Q/logs/cap-all-$N.txt 2>&1
grep -E "IDENTICAL|DIFFER|the same|DONE|EXIT=[^0]|===" $Q/logs/cap-all-$N.txt | cut -c1-200
bash $P/qemu-cap-more.sh $N fps3 > $Q/logs/cap-more-$N.txt 2>&1
grep -E "IDENTICAL|DIFFER|IDENT|^[0-9]\. |===|DONE" $Q/logs/cap-more-$N.txt | cut -c1-220
bash $P/qemu-cap-pics.sh $P/push/$N zeldaph mphunters 2>&1 | grep -E "compared|DIFFERS|DONE" | cut -c1-200
echo CAP_BUILD_DONE
