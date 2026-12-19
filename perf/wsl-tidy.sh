#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/wsl-tidy.sh) — the work area under ~/ffwork slimmed on 2026-12-20:
# what a build or a package script makes again (the extracted rootfs, the package output and its verification copy),
# the qemu comparisons' bulky outputs (the picture dumps: their comparisons are recorded), and the build directories of
# branches that are not built now (their worktrees are gone; build.sh makes them again from the branches). Literal paths.
# Stays: base/ (the 0.8.0 update the package is built on), ui/ (banana-ui), bds-a64-verify/ (package-0805.sh compares
# against it), perf/base-pgo (the live build), perf/pgo-base*, perf/pgo-base-pgo, the logs and small outputs
set -u
W=/home/qianj/ffwork
cd $W || exit 1
echo "--- before: $(du -sh $W 2>/dev/null | cut -f1)"
echo "--- the biggest files of perf/q:"; find $W/perf/q -type f -size +1M 2>/dev/null | sed -E 's/[0-9]+(\.[a-z]+)?$/N\1/' | sort | uniq -c | sort -rn | head -8
find $W/perf/q -type f -name '*.ppm' -delete
find $W/perf/q -type f -size +2M -delete
sudo rm -rf /home/qianj/ffwork/rootfs
rm -rf /home/qianj/ffwork/out /home/qianj/ffwork/verify
rm -rf /home/qianj/ffwork/perf/final /home/qianj/ffwork/perf/jit /home/qianj/ffwork/perf/gengis2 /home/qianj/ffwork/perf/dcache
rm -rf /home/qianj/ffwork/perf/cpushader /home/qianj/ffwork/perf/core /home/qianj/ffwork/perf/corebase /home/qianj/ffwork/perf/base-nopgo
rm -rf /home/qianj/ffwork/perf/cpushader-nopgo /home/qianj/ffwork/perf/src-base5245
rm -rf /home/qianj/ffwork/perf/host-dcache /home/qianj/ffwork/perf/host-core /home/qianj/ffwork/perf/host-base
rm -rf /home/qianj/ffwork/perf/host-cpubase /home/qianj/ffwork/perf/host-cpushader
rm -rf /home/qianj/ffwork/perf/pgo-final /home/qianj/ffwork/perf/pgo-gengis2 /home/qianj/ffwork/perf/pgo-dcache /home/qianj/ffwork/perf/pgo-cpushader
rm -rf /home/qianj/ffwork/perf/pgo-corebase /home/qianj/ffwork/perf/pgo-core /home/qianj/ffwork/perf/pgo-jit
rm -rf /home/qianj/ffwork/bds-a64 /home/qianj/ffwork/bds-a64-pgo-br /home/qianj/ffwork/bds-a64-ffdraw /home/qianj/ffwork/bds-a64-nopgo
rm -rf /home/qianj/ffwork/bds-pgo /home/qianj/ffwork/bds-pgo2 /home/qianj/ffwork/bds-pgo3
echo "--- after: $(du -sh $W 2>/dev/null | cut -f1)"
du -sh $W/* 2>/dev/null | sort -rh | head -14
du -sh $W/perf/* 2>/dev/null | sort -rh | head -10
echo WSL_TIDY_DONE
