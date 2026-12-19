#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/final-build.sh <name>)
# The final build of the capture round (the capture change and the FPS counter's transparent words), from the bds-perf
# tree as it stands: built with the PGO profiles (perf/build.sh), then qemu-cap-build.sh's checks on it: the Pokémon
# White reference (integ-check), the two capture games on/off, the release binary against it, undrawn frames, a savestate
# reload, Pokémon White at 4x with its thread, the pictures
set -u
P=/mnt/e/bananaos/.ref/perf
N=${1:-final}
bash $P/build.sh $N auto 2>&1 | grep -E "CFG=|BUILD|error|Error|warning: unused|push|sha256|^[0-9a-f]{16}" | tail -15
bash $P/qemu-cap-build.sh $N 2>&1 | tail -60
echo FINAL_BUILD_DONE
