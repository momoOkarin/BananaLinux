#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/qemu-cap-all.sh <binary> <frames> <rom> [<rom> ...])
# qemu-cap-check.sh for each game, on one build
set -u
P=/mnt/e/bananaos/.ref/perf
BIN=$1; N=$2; shift 2
for rom in "$@"; do
    echo "=== $rom"
    bash $P/qemu-cap-check.sh "$BIN" "cap-$rom" $N $rom
done
echo CAP_ALL_DONE
