#!/bin/bash
# (run inside WSL: wsl bash /mnt/e/bananaos/.ref/perf/gpubench-build.sh) — gpubench.c cross-built with the package's
# toolchain (Bootlin aarch64 glibc), like the emulator's binary; the result in perf/push/gpubench
set -e
P=/mnt/e/bananaos/.ref/perf
TCD=/home/qianj/bootlin/aarch64--glibc--stable-2025.08-1/bin
mkdir -p $P/push
${TCD}/aarch64-buildroot-linux-gnu-gcc -O2 -Wall -Wextra -o $P/push/gpubench $P/gpubench.c -ldl
${TCD}/aarch64-buildroot-linux-gnu-strip $P/push/gpubench
ls -la $P/push/gpubench
${TCD}/aarch64-buildroot-linux-gnu-readelf -d $P/push/gpubench | grep NEEDED
echo GPUBENCH_BUILD_DONE
