#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/build-push.sh <name>) — the bds-perf tree as it stands, an
# incremental PGO build of /home/qianj/ffwork/perf/base-pgo, copied to perf/push/<name> (integ-check.sh's build half
# alone: no qemu checks; for a debug build)
set -u
NAME=${1:?name}
P=/mnt/e/bananaos/.ref/perf
W=/home/qianj/ffwork/perf
cmake --build "$W/base-pgo" --target bananads -j24 > "$W/logs/$NAME.build.log" 2>&1
rc=$?
if [ $rc != 0 ] || grep -q -E "error:|internal compiler|Error [0-9]" "$W/logs/$NAME.build.log"; then
    echo "BUILD_FAILED rc=$rc"; grep -n -E "error:|internal compiler|Error [0-9]" "$W/logs/$NAME.build.log" | head -20; exit 1
fi
echo BUILD_CLEAN
cp "$W/base-pgo/bananads" "$P/push/$NAME" && sha256sum "$P/push/$NAME" | cut -c1-16
echo BUILD_PUSH_DONE
